import { Firestore } from "firebase-admin/firestore";
import { phraseFor } from "./drinks";

/** One recipient device: an APNs device token (direct delivery) and/or an FCM token. */
export type PushTarget = { uid: string; apns?: string; fcm?: string };
/**
 * Delivery hints. `collapseId` makes a newer push replace an older one with the
 * same id on the lock screen (APNs apns-collapse-id, 64 bytes max); `threadId`
 * groups what is left. Both are per drinker for drink pushes: someone who logs
 * three rounds in an evening leaves one notification, not three stale ones
 * (Tim, 2026-12-31: "als je meerdere open hebt van iemand ... dan gaat er wat
 * fout" — the older ones pointed at drinks the server had already deleted).
 */
export type PushOptions = { collapseId?: string; threadId?: string };
export type Pusher = (targets: PushTarget[], title: string, body: string, data: Record<string, string>, opts?: PushOptions) => Promise<void>;

/** The per-drinker thread and collapse id of a drink push. */
export function drinkThread(ownerUid: string): string {
  return `beer-${ownerUid}`.slice(0, 64);
}

/** The data on a drink push: the drink, and who is drinking so a tap on a
 * stale notification can still land on that person's current drink. */
export function drinkPushData(beerId: string, beer: BeerDoc): Record<string, string> {
  return { beerId, ownerUid: beer.ownerUid, ownerName: beer.ownerName };
}

async function targetFor(db: Firestore, uid: string): Promise<PushTarget | undefined> {
  const doc = await db.doc(`users/${uid}/private/push`).get();
  const apns = doc.get("apnsToken") as string | undefined;
  const fcm = doc.get("token") as string | undefined;
  if (!apns && !fcm) return undefined;
  return { uid, apns, fcm };
}

export type BeerDoc = { ownerUid: string; ownerName: string; hasPhoto: boolean; place?: string; drink?: string; variant?: string };

export async function fanoutBeerCreated(db: Firestore, push: Pusher, beerId: string, beer: BeerDoc) {
  const friends = await db.collection(`friendships/${beer.ownerUid}/friends`).get();
  const targets: PushTarget[] = [];
  for (const f of friends.docs) {
    // Blocks silence pushes in both directions, matching getPhotoOnce.
    const [friendBlockedOwner, ownerBlockedFriend] = await Promise.all([
      db.doc(`blocks/${f.id}/blocked/${beer.ownerUid}`).get(),
      db.doc(`blocks/${beer.ownerUid}/blocked/${f.id}`).get(),
    ]);
    if (friendBlockedOwner.exists || ownerBlockedFriend.exists) continue;
    const target = await targetFor(db, f.id);
    if (target) targets.push(target);
  }
  if (targets.length === 0) return;
  const { title, body } = beerPushCopy(beer);
  const thread = drinkThread(beer.ownerUid);
  await push(targets, title, body, drinkPushData(beerId, beer), { collapseId: thread, threadId: thread });
}

/** The "X is having a pint at Y" title and body, shared by the fanout and notifyBeerTo. */
export function beerPushCopy(beer: BeerDoc): { title: string; body: string } {
  const body = beer.hasPhoto ? "They added a photo. You get one look." : "Cheers back? 🍻";
  const what = phraseFor(beer);
  const title = beer.place
    ? `${beer.ownerName} is having ${what} at ${beer.place}`
    : `${beer.ownerName} is having ${what}`;
  return { title, body };
}

/**
 * The drink push for ONE person, e.g. a new mate of the review account who
 * should hear about its live drink once (its drinks are written with
 * `noPush`, so the normal fanout never runs for them). Caller checks blocks.
 */
export async function notifyBeerTo(db: Firestore, push: Pusher, uid: string, beerId: string, beer: BeerDoc) {
  const target = await targetFor(db, uid);
  if (!target) return;
  const { title, body } = beerPushCopy(beer);
  const thread = drinkThread(beer.ownerUid);
  await push([target], title, body, drinkPushData(beerId, beer), { collapseId: thread, threadId: thread });
}

/**
 * Someone asked to be your mate. Without this a request is silent: it lands in
 * the other person's Mates tab and they have no reason to look (three requests
 * sat unaccepted on 2026-09-19, which is what "toevoegen gaat fout" was).
 */
export async function notifyFriendRequest(db: Firestore, push: Pusher, toUid: string, fromUid: string, fromName: string) {
  // A block in either direction silences it, matching every other push.
  const [blockedThem, blockedUs] = await Promise.all([
    db.doc(`blocks/${toUid}/blocked/${fromUid}`).get(),
    db.doc(`blocks/${fromUid}/blocked/${toUid}`).get(),
  ]);
  if (blockedThem.exists || blockedUs.exists) return;
  const target = await targetFor(db, toUid);
  if (!target) return;
  await push([target], `${fromName} wants to be your mate 🍻`, "Open PubDates to accept.", {});
}

export async function notifyCheers(db: Firestore, push: Pusher, beerOwnerUid: string, cheererUid: string) {
  const [target, cheerser] = await Promise.all([
    targetFor(db, beerOwnerUid), db.doc(`users/${cheererUid}`).get(),
  ]);
  if (!target) return;
  await push([target], `${cheerser.get("usernameLower")} cheersed you 🍻`, "Proost!", {});
}

export type ReplyKind = "onmyway" | "jealous";
/** The two a push notification's own buttons can send; also legacy wire values. */
export const replyCopy: Record<ReplyKind, { title: (name: string) => string; body: string; emoji: string }> = {
  onmyway: { title: (name) => `${name} is on the way 🏃`, body: "Order one for them?", emoji: "🏃" },
  jealous: { title: (name) => `${name} is jealous 😩`, body: "Enjoy it for both of you.", emoji: "😩" },
};

/** The reaction as stored: a `reaction` string, or a legacy `kind` mapped to its emoji. */
export function reactionValue(data: { reaction?: unknown; kind?: unknown }): string | undefined {
  if (typeof data.reaction === "string" && data.reaction.length > 0) return data.reaction.slice(0, 24);
  if (typeof data.kind === "string" && data.kind in replyCopy) return replyCopy[data.kind as ReplyKind].emoji;
  return undefined;
}

/**
 * `reaction` is what the mate actually sent: an emoji, a few words, or the
 * emoji a legacy `kind` maps to. The two fixed kinds keep their own copy since
 * it reads better than the generic line.
 */
export async function notifyReply(db: Firestore, push: Pusher, beerOwnerUid: string, replierUid: string, reaction: string) {
  const [target, replier] = await Promise.all([
    targetFor(db, beerOwnerUid), db.doc(`users/${replierUid}`).get(),
  ]);
  if (!target) return;
  const name = replier.get("usernameLower");
  const legacy = Object.values(replyCopy).find((c) => c.emoji === reaction);
  const title = legacy ? legacy.title(name) : `${name} reacted ${reaction}`;
  const body = legacy ? legacy.body : "Proost!";
  await push([target], title, body, {});
}

type NoteDoc = { uid: string; displayName: string; text: string };

/**
 * A member told the group something ("er wordt lekker gejand op deze
 * zaterdagmiddag"): the other members hear it, the author never does — they
 * just typed it. Title carries the group name so a push from two groups at
 * once is still readable.
 */
export async function fanoutGroupNote(db: Firestore, push: Pusher, groupId: string, noteId: string, note: NoteDoc) {
  const [group, members] = await Promise.all([
    db.doc(`groups/${groupId}`).get(),
    db.collection(`groups/${groupId}/members`).get(),
  ]);
  const targets: PushTarget[] = [];
  for (const m of members.docs) {
    if (m.id === note.uid) continue;
    // Blocks silence pushes in both directions, matching every other push.
    const [memberBlockedAuthor, authorBlockedMember] = await Promise.all([
      db.doc(`blocks/${m.id}/blocked/${note.uid}`).get(),
      db.doc(`blocks/${note.uid}/blocked/${m.id}`).get(),
    ]);
    if (memberBlockedAuthor.exists || authorBlockedMember.exists) continue;
    const target = await targetFor(db, m.id);
    if (target) targets.push(target);
  }
  if (targets.length === 0) return;
  const name = note.displayName || "Someone";
  const groupName = group.get("name") as string | undefined;
  await push(targets, groupName ? `${name} in ${groupName}` : name, note.text, { groupId, noteId });
}
