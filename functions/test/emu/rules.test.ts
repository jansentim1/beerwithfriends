import { describe, it, beforeAll, afterAll, beforeEach } from "vitest";
import { readFileSync } from "node:fs";
import {
  initializeTestEnvironment, assertSucceeds, assertFails, RulesTestEnvironment,
} from "@firebase/rules-unit-testing";
import {
  doc, getDoc, setDoc, deleteDoc, updateDoc,
  collection, getDocs, query, where, orderBy, serverTimestamp, Timestamp, documentId,
} from "firebase/firestore";
import { ref, getBytes, uploadBytes, deleteObject } from "firebase/storage";
import { GeoPoint } from "firebase/firestore";

// Paths are relative to the vitest working dir (functions/).
const firestoreRules = readFileSync("../firestore.rules", "utf8");
const storageRules = readFileSync("../storage.rules", "utf8");

let env: RulesTestEnvironment;

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-beerwithme",
    firestore: { rules: firestoreRules },
    storage: { rules: storageRules },
  });
});

afterAll(async () => {
  await env.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.clearStorage();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "friendships/owner/friends/friend"), { since: 1 });
    // Two ex-friends with a block, one per direction: "blockee": owner blocked
    // them; "blocker": they blocked owner. Blocking severs the friendship
    // (onBlockCreated), so no friendship edges exist for either.
    await setDoc(doc(db, "blocks/owner/blocked/blockee"), { at: 1 });
    await setDoc(doc(db, "blocks/blocker/blocked/owner"), { at: 1 });
    await setDoc(doc(db, "beers/b1"), {
      ownerUid: "owner", ownerName: "Tim", hasPhoto: true, photoPath: "photos/b1.jpg",
      cheersCount: 0, createdAt: 1, expiresAt: 9999999999999,
    });
  });
});

const fs = (uid: string) => env.authenticatedContext(uid).firestore();

// Schema-valid beer payload: createdAt must be serverTimestamp() (rules pin it
// to request.time) and expiresAt must land within (now, now + 25h].
const validBeer = (ownerUid: string) => ({
  ownerUid, ownerName: "Tim", hasPhoto: false, photoPath: "",
  cheersCount: 0, createdAt: serverTimestamp(),
  expiresAt: Timestamp.fromMillis(Date.now() + 24 * 3600_000),
});

describe("firestore rules: beers", () => {
  it("friend reads beer; stranger and unauthenticated cannot", async () => {
    await assertSucceeds(getDoc(doc(fs("friend"), "beers/b1")));
    await assertFails(getDoc(doc(fs("stranger"), "beers/b1")));
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), "beers/b1")));
  });

  it("owner reads own beer", async () => {
    await assertSucceeds(getDoc(doc(fs("owner"), "beers/b1")));
  });

  it("beer read denied when the owner blocked the caller", async () => {
    await assertFails(getDoc(doc(fs("blockee"), "beers/b1")));
  });

  it("beer read denied when the caller blocked the owner", async () => {
    await assertFails(getDoc(doc(fs("blocker"), "beers/b1")));
  });

  it("feed `in` query over friends' beers succeeds; same query by a stranger fails", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      for (const f of ["f1", "f2", "f3"]) {
        await setDoc(doc(db, `friendships/${f}/friends/reader`), { since: 1 });
        await setDoc(doc(db, `beers/beer-${f}`), {
          ownerUid: f, ownerName: f, hasPhoto: false, photoPath: "",
          cheersCount: 0, createdAt: 1, expiresAt: 9999999999999,
        });
      }
    });
    const feed = (uid: string) =>
      getDocs(query(collection(fs(uid), "beers"), where("ownerUid", "in", ["f1", "f2", "f3"])));
    await assertSucceeds(feed("reader"));
    await assertFails(feed("stranger"));
  });

  it("only owner creates own beer with matching ownerUid", async () => {
    const me = fs("owner");
    await assertSucceeds(setDoc(doc(me, "beers/b2"), validBeer("owner")));
    await assertFails(setDoc(doc(me, "beers/b3"), validBeer("someone-else")));
  });

  it("replies: a mate reacts, may switch, never deletes, never on own beer", async () => {
    // b1 is seeded by admin with owner "owner" and friend "friend".
    const friend = fs("friend");
    // Free-form, but bounded: the refusals first, then the create, then the
    // switch (allowed since 25-12-2026) and the switches that stay refused.
    await assertFails(setDoc(doc(friend, "beers/b1/replies/friend"), { uid: "friend", reaction: "", at: Timestamp.now() }));
    await assertFails(setDoc(doc(friend, "beers/b1/replies/friend"), { uid: "friend", reaction: "x".repeat(25), at: Timestamp.now() }));
    await assertFails(setDoc(doc(friend, "beers/b1/replies/friend"), { uid: "friend", reaction: 42, at: Timestamp.now() }));
    await assertSucceeds(setDoc(doc(friend, "beers/b1/replies/friend"), { uid: "friend", reaction: "kom janne", at: Timestamp.now() }));
    await assertSucceeds(setDoc(doc(friend, "beers/b1/replies/friend"), { uid: "friend", reaction: "😂", at: Timestamp.now() })); // switch
    await assertFails(setDoc(doc(friend, "beers/b1/replies/friend"), { uid: "friend", reaction: "x".repeat(25), at: Timestamp.now() })); // bad switch
    await assertFails(setDoc(doc(friend, "beers/b1/replies/friend"), { uid: "friend", kind: "jealous", at: Timestamp.now() })); // legacy shape only on create
    await assertFails(setDoc(doc(fs("stranger"), "beers/b1/replies/friend"), { uid: "friend", reaction: "🔥", at: Timestamp.now() })); // not yours
    await assertFails(deleteDoc(doc(friend, "beers/b1/replies/friend")));
    await assertFails(setDoc(doc(fs("stranger"), "beers/b1/replies/stranger"), { uid: "stranger", reaction: "🔥", at: Timestamp.now() }));
    await assertFails(setDoc(doc(fs("owner"), "beers/b1/replies/owner"), { uid: "owner", reaction: "🔥", at: Timestamp.now() }));
    await assertFails(setDoc(doc(fs("friend"), "beers/b1/replies/friend"), { uid: "friend", kind: "wave", at: Timestamp.now() }));

  });

  it("beer create: drink enum and place coordinate (only with a place)", async () => {
    const me = fs("owner");
    await assertSucceeds(setDoc(doc(me, "beers/bd1"), { ...validBeer("owner"), drink: "wine" }));
    await assertSucceeds(setDoc(doc(me, "beers/bd6"), { ...validBeer("owner"), drink: "babymilk" }));
    await assertFails(setDoc(doc(me, "beers/bd2"), { ...validBeer("owner"), drink: "absinthe" }));
    // Since families: `variant` names the exact drink next to the old glass.
    await assertSucceeds(setDoc(doc(me, "beers/bd7"), { ...validBeer("owner"), drink: "pils", variant: "witbier" }));
    await assertSucceeds(setDoc(doc(me, "beers/bd8"), { ...validBeer("owner"), drink: "whisky", variant: "tequila" }));
    await assertFails(setDoc(doc(me, "beers/bd9"), { ...validBeer("owner"), drink: "pils", variant: "absinthe" }));
    await assertFails(setDoc(doc(me, "beers/bd10"), { ...validBeer("owner"), drink: "pils", variant: 7 }));
    await assertSucceeds(setDoc(doc(me, "beers/bd3"), { ...validBeer("owner"), place: "Café De Zon", placeCoordinate: new GeoPoint(52.37, 4.895) }));
    await assertFails(setDoc(doc(me, "beers/bd4"), { ...validBeer("owner"), placeCoordinate: new GeoPoint(52.37, 4.895) })); // no place
    await assertFails(setDoc(doc(me, "beers/bd5"), { ...validBeer("owner"), place: "x", placeCoordinate: { lat: 1, lng: 2 } }));
  });

  it("beer create: optional place is a short string, never coordinates", async () => {
    const me = fs("owner");
    await assertSucceeds(setDoc(doc(me, "beers/bp1"), { ...validBeer("owner"), place: "Café De Zon" }));
    await assertFails(setDoc(doc(me, "beers/bp2"), { ...validBeer("owner"), place: "x".repeat(61) }));
    await assertFails(setDoc(doc(me, "beers/bp3"), { ...validBeer("owner"), place: "" }));
    await assertFails(setDoc(doc(me, "beers/bp4"), { ...validBeer("owner"), place: { lat: 52.3, lng: 4.9 } }));
    await assertFails(setDoc(doc(me, "beers/bp5"), { ...validBeer("owner"), lat: 52.3 }));
  });

  it("beer create: optional caption is a short string", async () => {
    const me = fs("owner");
    await assertSucceeds(setDoc(doc(me, "beers/bc1"), { ...validBeer("owner"), caption: "eindelijk vrijdag" }));
    await assertSucceeds(setDoc(doc(me, "beers/bc2"), { ...validBeer("owner"), caption: "x".repeat(80) }));
    await assertFails(setDoc(doc(me, "beers/bc3"), { ...validBeer("owner"), caption: "x".repeat(81) }));
    await assertFails(setDoc(doc(me, "beers/bc4"), { ...validBeer("owner"), caption: "" }));
    await assertFails(setDoc(doc(me, "beers/bc5"), { ...validBeer("owner"), caption: 42 }));
  });

  it("beer create: a client cannot set the server-only noPush flag", async () => {
    const me = fs("owner");
    await assertFails(setDoc(doc(me, "beers/bn1"), { ...validBeer("owner"), noPush: true }));
    await assertFails(setDoc(doc(me, "beers/bn2"), { ...validBeer("owner"), noPush: false }));
  });

  it("beer create rejects immortal or malformed lifetimes", async () => {
    const me = fs("owner");
    // expiresAt beyond the 25h cap
    await assertFails(setDoc(doc(me, "beers/b4"), {
      ...validBeer("owner"), expiresAt: Timestamp.fromMillis(Date.now() + 48 * 3600_000),
    }));
    // expiresAt as a raw number
    await assertFails(setDoc(doc(me, "beers/b5"), {
      ...validBeer("owner"), expiresAt: 9999999999999,
    }));
    // client-set createdAt (anything but serverTimestamp) is rejected
    await assertFails(setDoc(doc(me, "beers/b6"), {
      ...validBeer("owner"), createdAt: Timestamp.now(),
    }));
  });

  it("client updates to beers are denied (even the owner)", async () => {
    await assertFails(updateDoc(doc(fs("owner"), "beers/b1"), { cheersCount: 99 }));
  });
});

describe("firestore rules: views", () => {
  it("views are function-only (no client writes)", async () => {
    await assertFails(setDoc(doc(fs("friend"), "beers/b1/views/friend"), { uid: "friend", viewedAt: 1 }));
  });

  it("viewer or beer owner can read a view record", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), "beers/b1/views/friend"), { uid: "friend", viewedAt: 1 });
    });
    await assertSucceeds(getDoc(doc(fs("friend"), "beers/b1/views/friend")));
    await assertSucceeds(getDoc(doc(fs("owner"), "beers/b1/views/friend")));
    await assertFails(getDoc(doc(fs("stranger"), "beers/b1/views/friend")));
  });
});

describe("firestore rules: cheers", () => {
  it("friend cheerses own doc id with uid field; stranger cannot", async () => {
    await assertSucceeds(setDoc(doc(fs("friend"), "beers/b1/cheers/friend"), { uid: "friend", at: Timestamp.now() }));
    await assertFails(setDoc(doc(fs("stranger"), "beers/b1/cheers/stranger"), { uid: "stranger", at: Timestamp.now() }));
  });

  it("cheers create requires data.uid == auth.uid", async () => {
    await assertFails(setDoc(doc(fs("friend"), "beers/b1/cheers/friend"), { at: Timestamp.now() }));
    await assertFails(setDoc(doc(fs("friend"), "beers/b1/cheers/friend"), { uid: "owner", at: Timestamp.now() }));
  });

  it("cheers create rejects non-timestamp `at` and extra keys", async () => {
    await assertFails(setDoc(doc(fs("friend"), "beers/b1/cheers/friend"), { uid: "friend", at: 1 }));
    await assertFails(setDoc(doc(fs("friend"), "beers/b1/cheers/friend"), { uid: "friend", at: Timestamp.now(), extra: true }));
  });

  it("cheers create denied under someone else's doc id", async () => {
    await assertFails(setDoc(doc(fs("friend"), "beers/b1/cheers/owner"), { uid: "friend", at: Timestamp.now() }));
  });

  it("cheers create denied when the owner blocked the caller", async () => {
    await assertFails(setDoc(doc(fs("blockee"), "beers/b1/cheers/blockee"), { uid: "blockee", at: Timestamp.now() }));
  });

  it("cheers create denied when the caller blocked the owner", async () => {
    await assertFails(setDoc(doc(fs("blocker"), "beers/b1/cheers/blocker"), { uid: "blocker", at: Timestamp.now() }));
  });

  it("cheers read gated to owner and friends: stranger fails on doc and collection", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), "beers/b1/cheers/friend"), { uid: "friend", at: 1 });
    });
    await assertFails(getDoc(doc(fs("stranger"), "beers/b1/cheers/friend")));
    await assertFails(getDocs(collection(fs("stranger"), "beers/b1/cheers")));
    await assertSucceeds(getDoc(doc(fs("friend"), "beers/b1/cheers/friend")));
    await assertSucceeds(getDocs(collection(fs("friend"), "beers/b1/cheers")));
    await assertSucceeds(getDocs(collection(fs("owner"), "beers/b1/cheers")));
  });

  it("cheers update/delete denied", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), "beers/b1/cheers/friend"), { uid: "friend", at: 1 });
    });
    await assertFails(setDoc(doc(fs("friend"), "beers/b1/cheers/friend"), { uid: "friend", at: Timestamp.now() }));
    await assertFails(deleteDoc(doc(fs("friend"), "beers/b1/cheers/friend")));
  });
});

describe("firestore rules: screenshots", () => {
  it("friend records own screenshot with uid field; owner reads it", async () => {
    await assertSucceeds(setDoc(doc(fs("friend"), "beers/b1/screenshots/friend"), { uid: "friend", at: Timestamp.now() }));
    await assertSucceeds(getDoc(doc(fs("owner"), "beers/b1/screenshots/friend")));
  });

  it("screenshot read denied for strangers", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), "beers/b1/screenshots/friend"), { uid: "friend", at: 1 });
    });
    await assertFails(getDoc(doc(fs("stranger"), "beers/b1/screenshots/friend")));
    await assertFails(getDocs(collection(fs("stranger"), "beers/b1/screenshots")));
  });

  it("screenshot create denied: stranger, wrong doc id, missing/mismatched uid field", async () => {
    await assertFails(setDoc(doc(fs("stranger"), "beers/b1/screenshots/stranger"), { uid: "stranger", at: Timestamp.now() }));
    await assertFails(setDoc(doc(fs("friend"), "beers/b1/screenshots/owner"), { uid: "friend", at: Timestamp.now() }));
    await assertFails(setDoc(doc(fs("friend"), "beers/b1/screenshots/friend"), { at: Timestamp.now() }));
    await assertFails(setDoc(doc(fs("friend"), "beers/b1/screenshots/friend"), { uid: "owner", at: Timestamp.now() }));
  });

  it("screenshot create denied when a block exists in either direction", async () => {
    await assertFails(setDoc(doc(fs("blockee"), "beers/b1/screenshots/blockee"), { uid: "blockee", at: Timestamp.now() }));
    await assertFails(setDoc(doc(fs("blocker"), "beers/b1/screenshots/blocker"), { uid: "blocker", at: Timestamp.now() }));
  });

  it("screenshot update/delete denied", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), "beers/b1/screenshots/friend"), { uid: "friend", at: 1 });
    });
    await assertFails(setDoc(doc(fs("friend"), "beers/b1/screenshots/friend"), { uid: "friend", at: Timestamp.now() }));
    await assertFails(deleteDoc(doc(fs("friend"), "beers/b1/screenshots/friend")));
  });
});

describe("firestore rules: usernames and users", () => {
  it("username reservation is create-once with own uid", async () => {
    const me = fs("u9");
    await assertSucceeds(setDoc(doc(me, "usernames/newname"), { uid: "u9" }));
    await assertFails(setDoc(doc(me, "usernames/othername"), { uid: "someone-else" }));
  });

  it("second username reservation by the same user is denied", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), "users/u9"), {
        usernameLower: "first", displayName: "First", beerCount: 0, createdAt: 1,
      });
    });
    await assertFails(setDoc(doc(fs("u9"), "usernames/second"), { uid: "u9" }));
  });

  it("username docs are immutable once created", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), "usernames/taken"), { uid: "u1" });
    });
    await assertFails(setDoc(doc(fs("u2"), "usernames/taken"), { uid: "u2" }));
    await assertFails(deleteDoc(doc(fs("u1"), "usernames/taken")));
  });

  it("users: only the owner writes their doc; any signed-in user reads", async () => {
    await assertSucceeds(setDoc(doc(fs("u1"), "users/u1"), { usernameLower: "tim", displayName: "Tim", beerCount: 0, createdAt: 1 }));
    await assertFails(setDoc(doc(fs("u2"), "users/u1"), { usernameLower: "evil", displayName: "Evil", beerCount: 0, createdAt: 1 }));
    await assertSucceeds(getDoc(doc(fs("u2"), "users/u1")));
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), "users/u1")));
  });

  it("no directory dumping: listing users or usernames fails even signed in", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, "users/u1"), { usernameLower: "tim", displayName: "Tim", beerCount: 0, createdAt: 1 });
      await setDoc(doc(db, "usernames/tim"), { uid: "u1" });
    });
    await assertFails(getDocs(collection(fs("u2"), "users")));
    await assertFails(getDocs(collection(fs("u2"), "usernames")));
    // single-doc gets stay open (username availability check, profile lookup)
    await assertSucceeds(getDoc(doc(fs("u2"), "users/u1")));
    await assertSucceeds(getDoc(doc(fs("u2"), "usernames/tim")));
  });

  it("users/{uid}/private: owner reads and writes; anyone else is denied", async () => {
    await assertSucceeds(setDoc(doc(fs("u1"), "users/u1/private/push"), { token: "tok-1" }));
    await assertSucceeds(getDoc(doc(fs("u1"), "users/u1/private/push")));
    await assertFails(getDoc(doc(fs("u2"), "users/u1/private/push")));
    await assertFails(setDoc(doc(fs("u2"), "users/u1/private/push"), { token: "stolen" }));
    await assertFails(getDocs(collection(fs("u2"), "users/u1/private")));
  });
});

describe("firestore rules: friend requests and friendships", () => {
  it("friend request: sender creates with fromUid field, recipient reads", async () => {
    await assertSucceeds(setDoc(doc(fs("friend"), "friendRequests/owner/incoming/friend"), { fromUid: "friend", fromUsername: "joost", fromDisplayName: "Joost", sentAt: Timestamp.now() }));
    await assertSucceeds(getDoc(doc(fs("owner"), "friendRequests/owner/incoming/friend")));
    await assertFails(setDoc(doc(fs("imposter"), "friendRequests/owner/incoming/friend"), { fromUid: "imposter", fromUsername: "x", fromDisplayName: "X", sentAt: Timestamp.now() }));
  });

  it("friend request create requires data.fromUid == auth.uid", async () => {
    await assertFails(setDoc(doc(fs("friend"), "friendRequests/owner/incoming/friend"), { sentAt: Timestamp.now() }));
    await assertFails(setDoc(doc(fs("friend"), "friendRequests/owner/incoming/friend"), { fromUid: "owner", sentAt: Timestamp.now() }));
  });

  it("friend request create enforces schema: no extra keys, timestamp sentAt", async () => {
    await assertFails(setDoc(doc(fs("friend"), "friendRequests/owner/incoming/friend"), { fromUid: "friend", fromUsername: "joost", fromDisplayName: "Joost", sentAt: 1 }));
    await assertFails(setDoc(doc(fs("friend"), "friendRequests/owner/incoming/friend"), { fromUid: "friend", fromUsername: "joost", fromDisplayName: "Joost", sentAt: Timestamp.now(), extra: 1 }));
  });

  it("friend request denied when a block exists in either direction", async () => {
    // owner blocked "blockee"; "blocker" blocked owner — neither may (re)request.
    await assertFails(setDoc(doc(fs("blockee"), "friendRequests/owner/incoming/blockee"), { fromUid: "blockee", fromUsername: "b", fromDisplayName: "B", sentAt: Timestamp.now() }));
    await assertFails(setDoc(doc(fs("blocker"), "friendRequests/owner/incoming/blocker"), { fromUid: "blocker", fromUsername: "h", fromDisplayName: "H", sentAt: Timestamp.now() }));
  });

  it("friendship edge: recipient accepts only with a pending request", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), "friendRequests/owner/incoming/newpal"), { fromUid: "newpal", sentAt: 1 });
    });
    await assertSucceeds(setDoc(doc(fs("owner"), "friendships/owner/friends/newpal"), { since: 1 }));
    await assertFails(setDoc(doc(fs("owner"), "friendships/owner/friends/uninvited"), { since: 1 }));
    // sender cannot materialize the edge themselves
    await assertFails(setDoc(doc(fs("newpal"), "friendships/owner/friends/newpal"), { since: 1 }));
  });

  it("either side can delete the friendship edge; strangers cannot", async () => {
    await assertSucceeds(deleteDoc(doc(fs("friend"), "friendships/owner/friends/friend")));
    await assertFails(deleteDoc(doc(fs("stranger"), "friendships/owner/friends/friend")));
  });
});

describe("firestore rules: groups", () => {
  // "member" is in g1, "stranger" is not; membership is the members doc, which
  // only the server writes. g2 is someone else's group entirely.
  beforeEach(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, "groups/g1"), { name: "De Kroeg", memberCount: 1, todayDate: "2026-09-12", todayCount: 0, totalCount: 0 });
      await setDoc(doc(db, "groups/g1/members/member"), { username: "tim", displayName: "Tim", joinedAt: 1, todayDate: "2026-09-12", todayCount: 0, totalCount: 0 });
      await setDoc(doc(db, "groups/g2"), { name: "De Rivalen", memberCount: 1, todayDate: "2026-09-12", todayCount: 0, totalCount: 0 });
      await setDoc(doc(db, "groups/g2/members/other"), { username: "joost", displayName: "Joost", joinedAt: 1, todayDate: "2026-09-12", todayCount: 0, totalCount: 0 });
    });
  });

  it("a member reads the group and its members; a non-member reads neither", async () => {
    await assertSucceeds(getDoc(doc(fs("member"), "groups/g1")));
    await assertSucceeds(getDocs(collection(fs("member"), "groups/g1/members")));
    await assertFails(getDoc(doc(fs("stranger"), "groups/g1")));
    await assertFails(getDocs(collection(fs("stranger"), "groups/g1/members")));
    await assertFails(getDoc(doc(fs("member"), "groups/g2")));
    await assertFails(getDocs(collection(fs("member"), "groups/g2/members")));
  });

  it("the app's query over my group ids passes; the old list-everything query and a stranger's ids do not", async () => {
    const byIds = (uid: string, ids: string[]) =>
      getDocs(query(collection(fs(uid), "groups"), where(documentId(), "in", ids)));
    await assertSucceeds(byIds("member", ["g1"]));
    await assertFails(byIds("member", ["g1", "g2"]));
    await assertFails(byIds("stranger", ["g1"]));
    await assertFails(getDocs(query(collection(fs("member"), "groups"), orderBy("todayCount", "desc"))));
  });

  const note = (uid: string, text: string) => ({ uid, displayName: "Tim", text, at: serverTimestamp() });

  it("a member posts a note; a non-member cannot", async () => {
    await assertSucceeds(setDoc(doc(fs("member"), "groups/g1/notes/n1"), note("member", "er wordt lekker gejand")));
    await assertFails(setDoc(doc(fs("stranger"), "groups/g1/notes/n2"), note("stranger", "laat mij erin")));
  });

  it("notes are 1..140 characters of text, nothing else", async () => {
    const me = fs("member");
    await assertSucceeds(setDoc(doc(me, "groups/g1/notes/ok"), note("member", "x".repeat(140))));
    await assertFails(setDoc(doc(me, "groups/g1/notes/long"), note("member", "x".repeat(141))));
    await assertFails(setDoc(doc(me, "groups/g1/notes/empty"), note("member", "")));
    await assertFails(setDoc(doc(me, "groups/g1/notes/num"), { ...note("member", "x"), text: 42 }));
    await assertFails(setDoc(doc(me, "groups/g1/notes/extra"), { ...note("member", "x"), extra: true }));
    await assertFails(setDoc(doc(me, "groups/g1/notes/noname"), { uid: "member", text: "x", at: serverTimestamp() }));
  });

  it("the author cannot be faked and `at` must be the server's clock", async () => {
    await assertFails(setDoc(doc(fs("member"), "groups/g1/notes/n3"), note("someone-else", "niet van mij")));
    await assertFails(setDoc(doc(fs("member"), "groups/g1/notes/n4"), { ...note("member", "x"), at: Timestamp.now() }));
  });

  it("members read the notes, outsiders cannot — not the doc, not the list", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), "groups/g1/notes/n1"), { uid: "member", displayName: "Tim", text: "proost", at: 1 });
    });
    await assertSucceeds(getDoc(doc(fs("member"), "groups/g1/notes/n1")));
    await assertSucceeds(getDocs(query(collection(fs("member"), "groups/g1/notes"), orderBy("at", "desc"))));
    await assertFails(getDoc(doc(fs("stranger"), "groups/g1/notes/n1")));
    await assertFails(getDocs(collection(fs("stranger"), "groups/g1/notes")));
  });

  it("a note is never edited; only its author deletes it", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, "groups/g1/notes/n1"), { uid: "member", displayName: "Tim", text: "proost", at: 1 });
      await setDoc(doc(db, "groups/g1/members/other"), { username: "joost", displayName: "Joost", joinedAt: 1 });
    });
    await assertFails(updateDoc(doc(fs("member"), "groups/g1/notes/n1"), { text: "iets anders" }));
    await assertFails(deleteDoc(doc(fs("other"), "groups/g1/notes/n1")));   // fellow member, not the author
    await assertSucceeds(deleteDoc(doc(fs("member"), "groups/g1/notes/n1")));
  });

  it("group and member docs stay server-only: a client cannot forge a ranking", async () => {
    await assertFails(updateDoc(doc(fs("member"), "groups/g1/members/member"), { todayCount: 99, totalCount: 99 }));
    await assertFails(setDoc(doc(fs("member"), "groups/g1/members/member"), { username: "tim", displayName: "Tim", joinedAt: 1, todayDate: "2026-09-12", todayCount: 99, totalCount: 99 }));
    await assertFails(deleteDoc(doc(fs("member"), "groups/g1/members/member")));
    await assertFails(updateDoc(doc(fs("member"), "groups/g1"), { totalCount: 999 }));
  });
});

describe("firestore rules: blocks and reports", () => {
  it("only the blocker manages their block list", async () => {
    await assertSucceeds(setDoc(doc(fs("u1"), "blocks/u1/blocked/u2"), { at: 1 }));
    await assertFails(setDoc(doc(fs("u2"), "blocks/u1/blocked/u3"), { at: 1 }));
    await assertFails(getDoc(doc(fs("u2"), "blocks/u1/blocked/u2")));
  });

  it("reports: create with own reporterUid only, never readable", async () => {
    await assertSucceeds(setDoc(doc(fs("u1"), "reports/r1"), { reporterUid: "u1", uid: "owner", reason: "spam" }));
    await assertFails(setDoc(doc(fs("u1"), "reports/r2"), { reporterUid: "someone-else", uid: "owner", reason: "spam" }));
    await assertFails(getDoc(doc(fs("u1"), "reports/r1")));
  });
});

describe("storage rules", () => {
  const jpegBytes = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0x00]);

  it("nobody reads photos directly — not even the owner", async () => {
    await assertFails(getBytes(ref(env.authenticatedContext("owner").storage(), "photos/b1.jpg")));
    await assertFails(getBytes(ref(env.authenticatedContext("friend").storage(), "photos/b1.jpg")));
  });

  it("signed-in user uploads a small jpeg; wrong type and unauthenticated rejected", async () => {
    await assertSucceeds(uploadBytes(ref(env.authenticatedContext("owner").storage(), "photos/b2.jpg"), jpegBytes, { contentType: "image/jpeg" }));
    await assertFails(uploadBytes(ref(env.authenticatedContext("owner").storage(), "photos/b3.jpg"), jpegBytes, { contentType: "image/png" }));
    await assertFails(uploadBytes(ref(env.unauthenticatedContext().storage(), "photos/b4.jpg"), jpegBytes, { contentType: "image/jpeg" }));
  });

  it("photos cannot be deleted by clients", async () => {
    // Note: an overwrite-denied assertion would be ideal too, but the Storage
    // emulator evaluates an overwrite of an existing object as `create` (in
    // production it is an `update`, which these rules deny).
    await assertSucceeds(uploadBytes(ref(env.authenticatedContext("owner").storage(), "photos/b5.jpg"), jpegBytes, { contentType: "image/jpeg" }));
    await assertFails(deleteObject(ref(env.authenticatedContext("owner").storage(), "photos/b5.jpg")));
  });

  it("everything outside photos/ is denied", async () => {
    await assertFails(uploadBytes(ref(env.authenticatedContext("owner").storage(), "avatars/a.jpg"), jpegBytes, { contentType: "image/jpeg" }));
    await assertFails(getBytes(ref(env.authenticatedContext("owner").storage(), "avatars/a.jpg")));
  });
});
