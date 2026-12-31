import { describe, it, expect, beforeEach } from "vitest";
import { Timestamp } from "firebase-admin/firestore";
import { initTestDb, seedUser, seedFriends, clearDb } from "./helpers";
import { fanoutBeerCreated, fanoutGroupNote, notifyBeerTo, notifyCheers, notifyFriendRequest, notifyReply, reactionValue, drinkThread, Pusher, PushOptions, PushTarget } from "../../src/pushes";

const db = initTestDb();
type Sent = { tokens: string[]; targets: PushTarget[]; title: string; body: string; data: Record<string, string>; opts?: PushOptions };
let sent: Sent[] = [];
const push: Pusher = async (targets, title, body, data, opts) => {
  sent.push({ tokens: targets.map((t) => t.fcm ?? t.apns ?? ""), targets, title, body, data, opts });
};

beforeEach(async () => {
  await clearDb(db);
  sent = [];
  await seedUser(db, "owner", "tim", "tok-owner");
  await seedUser(db, "friend", "joost", "tok-friend");
  await seedUser(db, "blocker", "hans", "tok-blocker");
  await seedFriends(db, "owner", "friend");
  await seedFriends(db, "owner", "blocker");
  await db.doc("blocks/blocker/blocked/owner").set({ at: Timestamp.now() });
});

const beer = { ownerUid: "owner", ownerName: "Tim", hasPhoto: true };

describe("fanoutBeerCreated", () => {
  it("pushes to friends with photo copy, skips blockers", async () => {
    await fanoutBeerCreated(db, push, "b1", beer);
    expect(sent).toHaveLength(1);
    expect(sent[0].tokens).toEqual(["tok-friend"]);
    expect(sent[0].title).toBe("Tim is having a pils 🍺");
    expect(sent[0].body).toContain("one look");
  });
  it("place goes into the title", async () => {
    await fanoutBeerCreated(db, push, "b1", { ...beer, place: "Café De Zon" });
    expect(sent[0].title).toBe("Tim is having a pils 🍺 at Café De Zon");
    sent = [];
    await fanoutBeerCreated(db, push, "b2", { ...beer, drink: "wine" });
    expect(sent[0].title).toBe("Tim is having a glass of wine 🍷");
  });
  it("no photo → plain copy", async () => {
    await fanoutBeerCreated(db, push, "b1", { ...beer, hasPhoto: false });
    expect(sent[0].body).not.toContain("one look");
  });
  it("one drinker, one notification: collapse + thread per owner, owner in the data", async () => {
    await fanoutBeerCreated(db, push, "b1", beer);
    await fanoutBeerCreated(db, push, "b2", beer);
    expect(sent).toHaveLength(2);
    expect(sent[0].data).toEqual({ beerId: "b1", ownerUid: "owner", ownerName: "Tim" });
    expect(sent[1].data.beerId).toBe("b2");
    expect(sent[0].opts).toEqual({ collapseId: "beer-owner", threadId: "beer-owner" });
    expect(sent[1].opts).toEqual(sent[0].opts);
    expect(drinkThread("x".repeat(100))).toHaveLength(64);
    sent = [];
    await notifyBeerTo(db, push, "friend", "b3", beer);
    expect(sent[0].data).toEqual({ beerId: "b3", ownerUid: "owner", ownerName: "Tim" });
    expect(sent[0].opts?.collapseId).toBe("beer-owner");
  });
  it("skips friends the owner has blocked", async () => {
    await seedUser(db, "outcast", "piet", "tok-outcast");
    await seedFriends(db, "owner", "outcast");
    await db.doc("blocks/owner/blocked/outcast").set({ at: Timestamp.now() });
    await fanoutBeerCreated(db, push, "b1", beer);
    expect(sent).toHaveLength(1);
    expect(sent[0].tokens).toEqual(["tok-friend"]);
  });
});

describe("notifyCheers", () => {
  it("pushes cheerser name to owner", async () => {
    await notifyCheers(db, push, "owner", "friend");
    expect(sent[0].tokens).toEqual(["tok-owner"]);
    expect(sent[0].title).toContain("joost");
  });
});

describe("notifyReply", () => {
  it("keeps the hand-written copy for the two notification-button reactions", async () => {
    await notifyReply(db, push, "owner", "friend", "🏃");
    expect(sent).toHaveLength(1);
    expect(sent[0].tokens).toEqual(["tok-owner"]);
    expect(sent[0].title).toBe("joost is on the way 🏃");
  });
  it("names any other reaction, emoji or words", async () => {
    await notifyReply(db, push, "owner", "friend", "🔥");
    await notifyReply(db, push, "owner", "friend", "kom janne");
    expect(sent.map((s) => s.title)).toEqual(["joost reacted 🔥", "joost reacted kom janne"]);
  });
  it("says nothing when the owner has no device", async () => {
    await notifyReply(db, push, "nobody", "friend", "🔥");
    expect(sent).toHaveLength(0);
  });
});

describe("reactionValue", () => {
  it("prefers the reaction, falls back to a legacy kind, else nothing", () => {
    expect(reactionValue({ reaction: "🔥" })).toBe("🔥");
    expect(reactionValue({ kind: "onmyway" })).toBe("🏃");
    expect(reactionValue({ kind: "jealous" })).toBe("😩");
    expect(reactionValue({ reaction: "x".repeat(40) })).toHaveLength(24);
    expect(reactionValue({ kind: "wave" })).toBeUndefined();
    expect(reactionValue({})).toBeUndefined();
  });
});

describe("notifyFriendRequest", () => {
  it("tells the person someone wants to add them", async () => {
    await notifyFriendRequest(db, push, "owner", "friend", "Joost");
    expect(sent).toHaveLength(1);
    expect(sent[0].tokens).toEqual(["tok-owner"]);
    expect(sent[0].title).toBe("Joost wants to be your mate 🍻");
  });
  it("stays silent across a block in either direction", async () => {
    await db.doc("blocks/owner/blocked/friend").set({ at: Timestamp.now() });
    await notifyFriendRequest(db, push, "owner", "friend", "Joost");
    expect(sent).toHaveLength(0);
    await db.doc("blocks/owner/blocked/friend").delete();
    await db.doc("blocks/friend/blocked/owner").set({ at: Timestamp.now() });
    await notifyFriendRequest(db, push, "owner", "friend", "Joost");
    expect(sent).toHaveLength(0);
  });
  it("says nothing when the recipient has no device", async () => {
    await notifyFriendRequest(db, push, "nobody", "friend", "Joost");
    expect(sent).toHaveLength(0);
  });
});

describe("fanoutGroupNote", () => {
  const note = { uid: "owner", displayName: "Gijs", text: "er wordt lekker gejand op deze zaterdagmiddag" };
  beforeEach(async () => {
    await db.doc("groups/g1").set({ name: "De Kroeg", memberCount: 3 });
    for (const uid of ["owner", "friend", "blocker"]) {
      await db.doc(`groups/g1/members/${uid}`).set({ username: uid, displayName: uid, todayCount: 0, totalCount: 0 });
    }
  });

  it("tells the other members, names the group, never the author", async () => {
    await fanoutGroupNote(db, push, "g1", "n1", note);
    expect(sent).toHaveLength(1);
    expect(sent[0].tokens).toEqual(["tok-friend"]);   // "blocker" blocked owner, author excluded
    expect(sent[0].title).toBe("Gijs in De Kroeg");
    expect(sent[0].body).toBe(note.text);
  });

  it("stays silent across a block the author made", async () => {
    await db.doc("blocks/owner/blocked/friend").set({ at: Timestamp.now() });
    await fanoutGroupNote(db, push, "g1", "n1", note);
    expect(sent).toHaveLength(0);
  });

  it("skips members without a device instead of failing", async () => {
    await seedUser(db, "silent", "piet");   // no push token
    await db.doc("groups/g1/members/silent").set({ username: "piet", displayName: "Piet" });
    await fanoutGroupNote(db, push, "g1", "n1", note);
    expect(sent[0].tokens).toEqual(["tok-friend"]);
  });

  it("a note in a group of one pushes nobody", async () => {
    await db.doc("groups/g1/members/friend").delete();
    await db.doc("groups/g1/members/blocker").delete();
    await fanoutGroupNote(db, push, "g1", "n1", note);
    expect(sent).toHaveLength(0);
  });
});
