const SuperOfferSnapshot = require('../admin/models/superOfferSnapshot');

function isObj(v) {
    return !!v && typeof v === 'object' && !Array.isArray(v);
}

function genSoId(packageName) {
    const pkg = String(packageName || 'app').replace(/[^a-zA-Z0-9]/g, '').substring(0, 15) || 'app';
    return 'SO_' + pkg + '_' + Date.now() + '_' + Math.random().toString(36).substring(2, 6);
}

/**
 * Create / update a snapshot document (upsert by superOfferId).
 * `status` is only applied on insert unless `forceStatus` is true.
 */
async function saveSnapshot({
    superOfferId, userId, userEmail, packageName, appName,
    snapshot, status, forceStatus = false, gemsDeducted, unlockedAt,
}) {
    const soId = String(superOfferId || (isObj(snapshot) ? snapshot.superOfferId : '') || '').trim();
    if (!soId || !isObj(snapshot)) return null;

    const $set = { snapshot: { ...snapshot, superOfferId: soId } };
    if (userId) $set.userId = String(userId).trim();
    if (userEmail) $set.userEmail = String(userEmail);
    if (packageName) $set.packageName = String(packageName);
    if (appName) $set.appName = String(appName);
    if (gemsDeducted !== undefined && gemsDeducted !== null) $set.gemsDeducted = Number(gemsDeducted) || 0;
    if (unlockedAt) $set.unlockedAt = unlockedAt;
    const methodNum = Number(snapshot.activeMethod);
    if (methodNum > 0) $set.activeMethod = methodNum;

    const $setOnInsert = {};
    if (forceStatus && status) {
        $set.status = status;
        $set.closedAt = status === 'active' ? null : new Date();
    } else {
        $setOnInsert.status = status || 'completed';
    }

    const update = { $set };
    if (Object.keys($setOnInsert).length) update.$setOnInsert = $setOnInsert;

    return SuperOfferSnapshot.findOneAndUpdate(
        { superOfferId: soId },
        update,
        { upsert: true, returnDocument: 'after', lean: true }
    );
}

/** Returns the frozen snapshot object of the user's currently active offer (or null). */
async function getActiveSnapshot(userId) {
    const uid = String(userId || '').trim();
    if (!uid) return null;
    const doc = await SuperOfferSnapshot.findOne({ userId: uid, status: 'active' })
        .sort({ updatedAt: -1 })
        .lean();
    return doc && isObj(doc.snapshot) ? doc.snapshot : null;
}

/** Returns the snapshot object for a specific superOfferId (or null). */
async function getSnapshotById(superOfferId) {
    const soId = String(superOfferId || '').trim();
    if (!soId) return null;
    const doc = await SuperOfferSnapshot.findOne({ superOfferId: soId }).lean();
    return doc && isObj(doc.snapshot) ? doc.snapshot : null;
}

/**
 * Replacement for `user.superOfferConfigSnapshot = X`.
 *  - X = null  -> closes the user's active snapshot(s)
 *  - X = obj   -> updates the active snapshot (keeps it active)
 */
async function setActiveSnapshot(userId, snapshot, closeStatus = 'completed') {
    const uid = String(userId || '').trim();
    if (!uid) return null;

    if (!isObj(snapshot)) {
        return SuperOfferSnapshot.updateMany(
            { userId: uid, status: 'active' },
            { $set: { status: closeStatus, closedAt: new Date() } }
        );
    }

    let soId = String(snapshot.superOfferId || '').trim();
    if (!soId) {
        const active = await SuperOfferSnapshot.findOne({ userId: uid, status: 'active' })
            .sort({ updatedAt: -1 })
            .lean();
        soId = active?.superOfferId || genSoId(snapshot.packageName);
    }
    return saveSnapshot({ superOfferId: soId, userId: uid, snapshot, status: 'active', forceStatus: true });
}

/** Close active snapshots for a list of user id variants (userId/email/gmail). */
async function closeActiveForUsers(uids, closeStatus = 'removed', packageName = null) {
    const list = (Array.isArray(uids) ? uids : [uids]).map(u => String(u || '').trim()).filter(Boolean);
    if (!list.length) return null;
    const filter = { userId: { $in: list }, status: { $in: ['active', 'pending'] } };
    if (packageName) filter.packageName = String(packageName);
    return SuperOfferSnapshot.updateMany(filter, { $set: { status: closeStatus, closedAt: new Date() } });
}

/**
 * Fills `configSnapshot` on history-like docs (lean objects or mongoose docs)
 * from the SuperOfferSnapshot collection, matched by superOfferId.
 * Falls back to any legacy value already present on the doc.
 */
async function attachSnapshots(docs) {
    const list = (Array.isArray(docs) ? docs : [docs]).filter(Boolean);
    if (!list.length) return docs;

    const ids = [...new Set(list.map(d => String(d.superOfferId || '').trim()).filter(Boolean))];
    if (!ids.length) return docs;

    const snaps = await SuperOfferSnapshot.find({ superOfferId: { $in: ids } }, { superOfferId: 1, snapshot: 1 }).lean();
    if (!snaps.length) return docs;
    const map = new Map(snaps.map(s => [s.superOfferId, s.snapshot]));

    for (const d of list) {
        const snap = map.get(String(d.superOfferId || '').trim());
        if (!isObj(snap)) continue;
        if (typeof d.set === 'function' && typeof d.unmarkModified === 'function') {
            d.set('configSnapshot', snap);
            d.unmarkModified('configSnapshot');
        } else {
            d.configSnapshot = snap;
        }
    }
    return docs;
}

module.exports = {
    genSoId,
    saveSnapshot,
    getActiveSnapshot,
    getSnapshotById,
    setActiveSnapshot,
    closeActiveForUsers,
    attachSnapshots,
};
