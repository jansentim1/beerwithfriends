import { onCall, HttpsError, FunctionsErrorCode } from "firebase-functions/v2/https";
import { onDocumentCreated, onDocumentUpdated } from "firebase-functions/v2/firestore";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { setGlobalOptions } from "firebase-functions/v2";
import { initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { getFirestore, FieldValue } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import { getMessaging } from "firebase-admin/messaging";
import { getPhotoOnceCore, PhotoError, PhotoErrorCode } from "./photo";
import { fanoutBeerCreated, fanoutGroupNote, notifyCheers, notifyFriendRequest, notifyReply, Pusher, reactionValue } from "./pushes";
import { sendApns, deadTokens } from "./apns";
import { loadApnsKey } from "./apnsKey";
import { createGroupCore, joinGroupCore, leaveGroupCore, countDrinkForGroups, enforceNoteCooldown, GroupError } from "./groups";
import { REVIEW_UID, autoAcceptReviewRequest, keepReviewMateAliveCore, PhotoUploader } from "./reviewMate";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { mirrorFriendship, severOnBlock, cleanupExpiredCore, deleteAccountCore, changeUsernameCore, changeDisplayNameCore, enforceDrinkCooldown, supersedeOlderDrinks, mirrorCheersName, mirrorReplyName, UsernameError, DisplayNameError, PhotoDeleter } from "./lifecycle";

// Colocated with Firestore + Storage (europe-west4); see .firebaserc / tools/deploy.sh.
setGlobalOptions({ region: "europe-west4" });
initializeApp();

// APNs auth key (.p8) lives in Secret Manager (APNS_KEY); see apnsKey.ts.

// The photo is delivered as bytes inside the callable response (base64), not as
// a signed URL: no reusable link exists, and no IAM signBlob permission is needed.
// Photos are ≤ 1080 px JPEGs (a few hundred KB); the callable limit is 10 MB.
async function photoBase64(photoPath: string): Promise<string> {
  const [bytes] = await getStorage().bucket().file(photoPath).download();
  return bytes.toString("base64");
}

const photoErrorStatus: Record<PhotoErrorCode, FunctionsErrorCode> = {
  NOT_FOUND: "not-found",
  NO_PHOTO: "not-found",
  NOT_FRIENDS: "permission-denied",
  EXPIRED: "failed-precondition",
  ALREADY_VIEWED: "failed-precondition",
};

// One instance stays warm. Measured in production: warm this answers in
// 0.1–0.35 s, but new instances spun up several times a day and a cold Node
// start is seconds — which is the pause before a photo appears.
export const getPhotoOnce = onCall({ minInstances: 1 }, async (req) => {
  if (!req.auth) throw new HttpsError("unauthenticated", "Sign in required");
  const beerId = req.data?.beerId;
  if (typeof beerId !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(beerId)) {
    throw new HttpsError("invalid-argument", "invalid beerId");
  }
  try {
    const photo = await getPhotoOnceCore(getFirestore(), photoBase64, req.auth.uid, beerId);
    return { photo, contentType: "image/jpeg" };
  } catch (e) {
    if (e instanceof PhotoError) {
      throw new HttpsError(photoErrorStatus[e.code], e.code, { code: e.code });
    }
    throw e;
  }
});

// Delivery: APNs directly for every device that registered an APNs token; FCM for
// the rest (only useful once the APNs key is also uploaded in the Firebase console).
const push: Pusher = async (targets, title, body, data, opts = {}) => {
  const db = getFirestore();
  const apnsTargets = targets.filter((t) => t.apns);
  const fcmTokens = targets.filter((t) => !t.apns && t.fcm).map((t) => t.fcm!);
  const work: Promise<unknown>[] = [];
  if (apnsTargets.length > 0) {
    work.push((async () => {
      const results = await sendApns(await loadApnsKey(), apnsTargets.map((t) => t.apns!), title, body, data, opts);
      for (const r of results) {
        if (r.status !== 200) console.warn(`apns ${r.status} ${r.reason ?? ""} for ${r.token.slice(0, 8)}…`);
      }
      const dead = new Set(deadTokens(results));
      await Promise.all(apnsTargets.filter((t) => dead.has(t.apns!)).map((t) =>
        db.doc(`users/${t.uid}/private/push`).update({ apnsToken: FieldValue.delete() })));
    })());
  }
  if (fcmTokens.length > 0) {
    work.push(getMessaging().sendEachForMulticast({
      tokens: fcmTokens, notification: { title, body }, data,
      apns: {
        headers: opts.collapseId ? { "apns-collapse-id": opts.collapseId } : {},
        payload: { aps: { threadId: opts.threadId, category: data.beerId ? "BEER" : undefined, sound: "default" } },
      },
    }));
  }
  await Promise.all(work);
};

export const onBeerCreated = onDocumentCreated("beers/{beerId}", async (event) => {
  const beer = event.data?.data();
  if (!beer) return;
  const createdAt = (beer.createdAt as { toDate?: () => Date } | undefined)?.toDate?.() ?? new Date();
  // Anti-spam: one drink per person per minute; extras are deleted, no pushes.
  // Fail OPEN: a broken check must never silence pushes for everyone.
  try {
    const ok = await enforceDrinkCooldown(getFirestore(), event.params.beerId, beer.ownerUid, createdAt);
    if (!ok) { console.warn(`cooldown: dropped beers/${event.params.beerId} from ${beer.ownerUid}`); return; }
  } catch (e) {
    console.error("cooldown check failed, continuing with fanout", e);
  }
  // One live drink per person, a day max: older ones go, a long expiry is
  // clamped. Fail open as well — the client hides superseded rows itself.
  try {
    await supersedeOlderDrinks(getFirestore(), storagePhotoDeleter, event.params.beerId, beer.ownerUid, createdAt);
  } catch (e) {
    console.error("supersede failed, continuing with fanout", e);
  }
  // Leaderboard: count the drink for every group the owner is in (never blocks pushes).
  countDrinkForGroups(getFirestore(), beer.ownerUid, createdAt).catch((e) => console.error("group count failed", e));
  // Server-written drinks (the review mate's) set noPush; rules keep clients from it.
  if (beer.noPush === true) return;
  await fanoutBeerCreated(getFirestore(), push, event.params.beerId,
    beer as { ownerUid: string; ownerName: string; hasPhoto: boolean; place?: string; drink?: string; variant?: string });
});

export const onCheersCreated = onDocumentCreated("beers/{beerId}/cheers/{uid}", async (event) => {
  const db = getFirestore();
  const beerRef = db.doc(`beers/${event.params.beerId}`);
  await beerRef.update({ cheersCount: FieldValue.increment(1) });
  // Who cheersed, by name, for the reactions sheet. Never blocks the push.
  await mirrorCheersName(db, event.params.beerId, event.params.uid)
    .catch((e) => console.error("cheers name mirror failed", e));
  const beer = await beerRef.get();
  if (beer.exists) await notifyCheers(db, push, beer.get("ownerUid"), event.params.uid);
});

export const changeUsername = onCall(async (req) => {
  if (!req.auth) throw new HttpsError("unauthenticated", "Sign in required");
  const raw = req.data?.username;
  if (typeof raw !== "string") throw new HttpsError("invalid-argument", "username required");
  try {
    return { username: await changeUsernameCore(getFirestore(), req.auth.uid, raw) };
  } catch (e) {
    if (e instanceof UsernameError) {
      const status: Record<string, FunctionsErrorCode> = {
        INVALID: "invalid-argument", TAKEN: "already-exists", TOO_SOON: "resource-exhausted", NO_PROFILE: "failed-precondition",
      };
      throw new HttpsError(status[e.code], e.code, { code: e.code });
    }
    throw e;
  }
});

export const changeDisplayName = onCall(async (req) => {
  if (!req.auth) throw new HttpsError("unauthenticated", "Sign in required");
  const raw = req.data?.displayName;
  if (typeof raw !== "string") throw new HttpsError("invalid-argument", "displayName required");
  try {
    return { displayName: await changeDisplayNameCore(getFirestore(), req.auth.uid, raw) };
  } catch (e) {
    if (e instanceof DisplayNameError) {
      const status: Record<string, FunctionsErrorCode> = { INVALID: "invalid-argument", NO_PROFILE: "failed-precondition" };
      throw new HttpsError(status[e.code], e.code, { code: e.code });
    }
    throw e;
  }
});

const groupErrorStatus: Record<string, FunctionsErrorCode> = {
  INVALID_NAME: "invalid-argument", NOT_FOUND: "not-found", FULL: "resource-exhausted",
  ALREADY_MEMBER: "already-exists", NOT_MEMBER: "failed-precondition", NO_PROFILE: "failed-precondition",
};
function groupCall<T>(fn: () => Promise<T>): Promise<T> {
  return fn().catch((e) => {
    if (e instanceof GroupError) throw new HttpsError(groupErrorStatus[e.code], e.code, { code: e.code });
    throw e;
  });
}

export const createGroup = onCall(async (req) => {
  if (!req.auth) throw new HttpsError("unauthenticated", "Sign in required");
  if (typeof req.data?.name !== "string") throw new HttpsError("invalid-argument", "name required");
  return groupCall(() => createGroupCore(getFirestore(), req.auth!.uid, req.data.name));
});

export const joinGroup = onCall(async (req) => {
  if (!req.auth) throw new HttpsError("unauthenticated", "Sign in required");
  if (typeof req.data?.code !== "string") throw new HttpsError("invalid-argument", "code required");
  return groupCall(() => joinGroupCore(getFirestore(), req.auth!.uid, req.data.code));
});

export const leaveGroup = onCall(async (req) => {
  if (!req.auth) throw new HttpsError("unauthenticated", "Sign in required");
  if (typeof req.data?.groupId !== "string") throw new HttpsError("invalid-argument", "groupId required");
  await groupCall(() => leaveGroupCore(getFirestore(), req.auth!.uid, req.data.groupId));
  return { ok: true };
});

export const onGroupNoteCreated = onDocumentCreated("groups/{groupId}/notes/{noteId}", async (event) => {
  const note = event.data?.data();
  if (!note) return;
  const at = (note.at as { toDate?: () => Date } | undefined)?.toDate?.() ?? new Date();
  // Anti-spam: one note per member per minute; extras are deleted, no pushes.
  // Fail OPEN like the drink cooldown: a broken check must not silence a group.
  try {
    const ok = await enforceNoteCooldown(getFirestore(), event.params.groupId, event.params.noteId, note.uid, at);
    if (!ok) { console.warn(`cooldown: dropped groups/${event.params.groupId}/notes/${event.params.noteId} from ${note.uid}`); return; }
  } catch (e) {
    console.error("note cooldown check failed, continuing with fanout", e);
  }
  await fanoutGroupNote(getFirestore(), push, event.params.groupId, event.params.noteId,
    note as { uid: string; displayName: string; text: string });
});

export const onReplyCreated = onDocumentCreated("beers/{beerId}/replies/{uid}", async (event) => {
  const db = getFirestore();
  const reaction = reactionValue(event.data?.data() ?? {});
  if (!reaction) return;
  const beerRef = db.doc(`beers/${event.params.beerId}`);
  // Mirror into the beer doc (admin-only field) so the feed shows the pills.
  await beerRef.update({ [`replies.${event.params.uid}`]: reaction });
  await mirrorReplyName(db, event.params.beerId, event.params.uid)
    .catch((e) => console.error("reply name mirror failed", e));
  const beer = await beerRef.get();
  if (beer.exists) await notifyReply(db, push, beer.get("ownerUid"), event.params.uid, reaction);
});

/// A mate switched their reaction (allowed since 2026-12-25): the mirror in
/// the beer doc follows, the owner gets no second push for it.
export const onReplyUpdated = onDocumentUpdated("beers/{beerId}/replies/{uid}", async (event) => {
  const reaction = reactionValue(event.data?.after.data() ?? {});
  if (!reaction) return;
  await getFirestore().doc(`beers/${event.params.beerId}`)
    .update({ [`replies.${event.params.uid}`]: reaction });
});

const storagePhotoDeleter: PhotoDeleter = async (path) => {
  await getStorage().bucket().file(path).delete({ ignoreNotFound: true });
};

export const onFriendRequestCreated = onDocumentCreated("friendRequests/{toUid}/incoming/{fromUid}", async (event) => {
  const data = event.data?.data();
  if (!data) return;
  // The review mate says yes by itself; it has no device to push to.
  if (event.params.toUid === REVIEW_UID) {
    await autoAcceptReviewRequest(getFirestore(), push, event.params.fromUid);
    return;
  }
  const name = (data.fromDisplayName as string | undefined) || (data.fromUsername as string | undefined) || "Someone";
  await notifyFriendRequest(getFirestore(), push, event.params.toUid, event.params.fromUid, name);
});

export const onFriendAccepted = onDocumentCreated("friendships/{uid}/friends/{friendUid}", async (event) => {
  await mirrorFriendship(getFirestore(), event.params.uid, event.params.friendUid);
});

export const onBlockCreated = onDocumentCreated("blocks/{uid}/blocked/{blockedUid}", async (event) => {
  await severOnBlock(getFirestore(), event.params.uid, event.params.blockedUid);
});

export const cleanupExpired = onSchedule("every 60 minutes", async () => {
  await cleanupExpiredCore(getFirestore(), storagePhotoDeleter);
});

const storagePhotoUploader: PhotoUploader = async (path, bytes) => {
  await getStorage().bucket().file(path).save(bytes, { contentType: "image/jpeg", resumable: false });
};

// Keeps a live drink on the review account while config/app.reviewMate is
// true (see docs/RUNBOOK.md "Review mate"). Off, it reads one doc and stops.
export const keepReviewMateAlive = onSchedule("every 45 minutes", async () => {
  const photo = readFileSync(join(__dirname, "..", "assets", "review-pint.jpg"));
  const result = await keepReviewMateAliveCore(getFirestore(), storagePhotoUploader, storagePhotoDeleter, photo);
  if (result !== "off") console.log(`review mate: ${result}`);
});

export const deleteAccount = onCall(async (req) => {
  if (!req.auth) throw new HttpsError("unauthenticated", "Sign in required");
  // Firestore first: deleteAccountCore is idempotent, so if the auth delete
  // fails the client can retry and skip straight to it. The reverse order
  // would strand unreachable data.
  await deleteAccountCore(getFirestore(), storagePhotoDeleter, req.auth.uid);
  try {
    await getAuth().deleteUser(req.auth.uid);
  } catch (e) {
    console.error(`deleteAccount: data erased but auth delete failed for ${req.auth.uid}; client must retry`, e);
    throw new HttpsError("internal", "RETRY_DELETE");
  }
  return { ok: true };
});
