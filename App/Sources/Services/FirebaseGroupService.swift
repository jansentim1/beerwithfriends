import BeerKit
import FirebaseFirestore
import FirebaseFunctions
import Foundation

/// Firebase-backed `GroupServicing`. Reads are live Firestore listeners (rules:
/// any signed-in user); all writes go through callables.
final class FirebaseGroupService: GroupServicing, @unchecked Sendable {
    private let uid: String
    private let db = Firestore.firestore()

    init(uid: String) { self.uid = uid }

    /// My groups, live. The mirror `users/{uid}/groups` says which groups I am
    /// in; the group docs themselves carry the counters that
    /// countDrinkForGroups writes, so each chunk of up to 30 ids (the `in`
    /// limit) gets its own listener on `groups`. The rules only let a member
    /// read a group, so this is also the only shape of query that passes.
    func observeGroups() -> AsyncThrowingStream<[GroupSummary], Error> {
        let db = self.db
        let uid = self.uid
        return AsyncThrowingStream { continuation in
            let state = MyGroupsState()
            let mineReg = db.collection("users/\(uid)/groups")
                .addSnapshotListener { snapshot, error in
                    if let error { continuation.finish(throwing: error); return }
                    guard let snapshot else { return }
                    let ids = snapshot.documents.map(\.documentID).sorted()
                    guard state.setIds(ids) else { return }   // same membership: keep the listeners
                    state.removeGroupListeners()
                    if ids.isEmpty {
                        continuation.yield([])
                        return
                    }
                    let chunks = stride(from: 0, to: ids.count, by: 30).map { Array(ids[$0..<min($0 + 30, ids.count)]) }
                    for (index, chunk) in chunks.enumerated() {
                        let reg = db.collection("groups")
                            .whereField(FieldPath.documentID(), in: chunk)
                            .addSnapshotListener { snapshot, error in
                                if let error { continuation.finish(throwing: error); return }
                                guard let snapshot else { return }
                                if let merged = state.set(chunk: index, of: chunks.count,
                                                          groups: snapshot.documents.compactMap(Self.summary(from:))) {
                                    continuation.yield(merged)
                                }
                            }
                        state.add(reg)
                    }
                }
            continuation.onTermination = { _ in
                mineReg.remove()
                state.removeGroupListeners()
            }
        }
    }

    private static func summary(from doc: QueryDocumentSnapshot) -> GroupSummary? {
        let d = doc.data()
        guard let name = d["name"] as? String else { return nil }
        return GroupSummary(
            id: doc.documentID,
            name: name,
            code: d["code"] as? String,
            memberCount: d["memberCount"] as? Int ?? 0,
            todayDate: d["todayDate"] as? String ?? "",
            todayCount: d["todayCount"] as? Int ?? 0,
            totalCount: d["totalCount"] as? Int ?? 0,
            todayOutCount: d["todayOutCount"] as? Int ?? 0,
            todayFirstAt: (d["todayFirstAt"] as? Timestamp)?.dateValue(),
            // Only members can read a group, so everything that arrives is mine.
            isMine: true
        )
    }

    /// Joined order; the ranking inside the group re-sorts on who is out
    /// (`GroupMemberRanking`), which countDrinkForGroups writes here.
    func members(of groupId: String) async throws -> [GroupMember] {
        let snapshot = try await db.collection("groups/\(groupId)/members").getDocuments()
        return snapshot.documents.map { doc in
            GroupMember(id: doc.documentID,
                        username: doc.get("username") as? String ?? "?",
                        displayName: doc.get("displayName") as? String ?? (doc.get("username") as? String ?? "?"),
                        joinedAt: (doc.get("joinedAt") as? Timestamp)?.dateValue() ?? Date(),
                        todayDate: doc.get("todayDate") as? String ?? "",
                        todayCount: doc.get("todayCount") as? Int ?? 0,
                        totalCount: doc.get("totalCount") as? Int ?? 0,
                        todayFirstAt: (doc.get("todayFirstAt") as? Timestamp)?.dateValue())
        }.sorted { $0.joinedAt < $1.joinedAt }
    }

    /// One-shot, like `members(of:)`: the sheet re-reads after it writes or
    /// deletes, which is also how it learns that the server's 60 s cooldown
    /// dropped a note.
    func notes(of groupId: String) async throws -> [GroupNote] {
        let snapshot = try await db.collection("groups/\(groupId)/notes")
            .order(by: "at", descending: true)
            .limit(to: 50)
            .getDocuments()
        let notes = snapshot.documents.compactMap { doc -> GroupNote? in
            guard let uid = doc.get("uid") as? String, let text = doc.get("text") as? String else { return nil }
            return GroupNote(id: doc.documentID,
                             uid: uid,
                             displayName: doc.get("displayName") as? String ?? "Someone",
                             text: text,
                             // `at` is a server timestamp: nil for the moment a
                             // local echo is still unacknowledged.
                             at: (doc.get("at") as? Timestamp)?.dateValue() ?? Date())
        }
        return GroupNote.newestFirst(notes)
    }

    func postNote(groupId: String, text: String, displayName: String) async throws {
        // serverTimestamp() is not a nicety: the rules demand `at == request.time`,
        // which is what makes the server-side cooldown unfakeable.
        _ = try await db.collection("groups/\(groupId)/notes").addDocument(data: [
            "uid": uid,
            "displayName": String(displayName.prefix(60)),
            "text": text,
            "at": FieldValue.serverTimestamp(),
        ])
    }

    func deleteNote(groupId: String, noteId: String) async throws {
        try await db.document("groups/\(groupId)/notes/\(noteId)").delete()
    }

    func create(name: String) async throws -> GroupSummary {
        let result = try await call("createGroup", ["name": name])
        return GroupSummary(id: result["id"] as? String ?? "", name: result["name"] as? String ?? name,
                            code: result["code"] as? String, memberCount: 1,
                            todayDate: GroupDay.today(), todayCount: 0, totalCount: 0, isMine: true)
    }

    func join(code: String) async throws -> GroupSummary {
        let result = try await call("joinGroup", ["code": code])
        return GroupSummary(id: result["id"] as? String ?? "", name: result["name"] as? String ?? "",
                            code: result["code"] as? String, memberCount: 0,
                            todayDate: GroupDay.today(), todayCount: 0, totalCount: 0, isMine: true)
    }

    func leave(groupId: String) async throws {
        _ = try await call("leaveGroup", ["groupId": groupId])
    }

    private func call(_ name: String, _ data: [String: Any]) async throws -> [String: Any] {
        do {
            let result = try await EmulatorConfig.functions(region: "europe-west4").httpsCallable(name).call(data)
            return result.data as? [String: Any] ?? [:]
        } catch {
            let nsError = error as NSError
            if nsError.domain == FunctionsErrorDomain,
               let details = nsError.userInfo[FunctionsErrorDetailsKey] as? [String: Any],
               let code = details["code"] as? String {
                switch code {
                case "NOT_FOUND": throw GroupError.notFound
                case "FULL": throw GroupError.full
                case "ALREADY_MEMBER": throw GroupError.alreadyMember
                case "INVALID_NAME": throw GroupError.invalidName
                case "NOT_MEMBER": throw GroupError.notMember
                default: break
                }
            }
            throw error
        }
    }
}

/// The membership ids and the group docs per chunk, behind one lock: the
/// mirror listener and the chunk listeners all fire on Firestore's queue.
private final class MyGroupsState: @unchecked Sendable {
    private let lock = NSLock()
    private var ids: [String] = []
    private var chunks: [Int: [GroupSummary]] = [:]
    private var registrations: [ListenerRegistration] = []

    /// Records the new membership; false when nothing changed.
    func setIds(_ new: [String]) -> Bool {
        lock.withLock {
            guard new != ids || registrations.isEmpty else { return false }
            ids = new
            chunks = [:]
            return true
        }
    }
    func add(_ reg: ListenerRegistration) { lock.withLock { registrations.append(reg) } }
    func removeGroupListeners() {
        let regs: [ListenerRegistration] = lock.withLock { let r = registrations; registrations = []; return r }
        regs.forEach { $0.remove() }
    }
    /// Stores one chunk's answer; the merged list once every chunk has answered.
    func set(chunk: Int, of count: Int, groups: [GroupSummary]) -> [GroupSummary]? {
        lock.withLock {
            chunks[chunk] = groups
            guard chunks.count == count else { return nil }
            return (0..<count).flatMap { chunks[$0] ?? [] }
        }
    }
}
