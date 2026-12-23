const mongoose = require('mongoose');

const superOfferHistorySchema = new mongoose.Schema({
    userId: {
        type: String,
        required: true,
        index: true,
    },
    userEmail: {
        type: String,
        default: '',
    },
    superOfferId: {
        type: String,
        default: '',
        index: true,
    },
    packageName: {
        type: String,
        required: true,
        index: true,
    },
    appName: {
        type: String,
        required: true,
    },
    activeMethod: {
        type: Number,
        default: 2,
    },
    stepNumber: {
        type: Number,
        default: 1,
    },
    stepName: {
        type: String,
        default: 'Install App',
    },
    stepType: {
        type: String,
        enum: ['install', 'screenshot', 'usage', 'removed', 'skipped', 'uninstalled', 'deduction', 'ad', 'watch_ad'],
        default: 'install',
    },
    status: {
        type: String,
        enum: ['started', 'in_progress', 'pending', 'pending_proof', 'approved', 'rejected', 'completed', 'skipped', 'removed', 'uninstalled', 'deducted'],
        default: 'completed',
        index: true,
    },
    coins: {
        type: Number,
        default: 0,
    },
    usageMinutes: {
        type: Number,
        default: 0,
    },
    proofImageUrl: {
        type: String,
        default: '',
    },
    rejectionReason: {
        type: String,
        default: '',
    },
    installedAt: {
        type: Date,
        default: null,
    },
    completedAt: {
        type: Date,
        default: null,
    },
    removedAt: {
        type: Date,
        default: null,
    },
    reviewedAt: {
        type: Date,
        default: null,
    },
    reviewedBy: {
        type: String,
        default: null,
    },
    isVerificationEnabled: {
        type: Boolean,
        default: false,
    },
    configSnapshot: {
        type: mongoose.Schema.Types.Mixed,
        default: null,
    },
    method: {
        type: Number,
        default: null,
        index: true,
    },
    stepsStatus: {
        type: mongoose.Schema.Types.Mixed,
        default: null,
    },
    createdAt: {
        type: Date,
        default: Date.now,
        index: true,
    },
    updatedAt: {
        type: Date,
        default: Date.now,
    },
});

superOfferHistorySchema.pre('save', function () {
    this.updatedAt = new Date();
});

// ===================================================================
// SNAPSHOT REDIRECT: configSnapshot is stored ONLY in the
// SuperOfferSnapshot collection (keyed by superOfferId).
// The `configSnapshot` key stays available on read for API compat.
// ===================================================================
function snapSvc() {
    return require('../../services/superOfferSnapshotService');
}

function isObj(v) {
    return !!v && typeof v === 'object' && !Array.isArray(v);
}

superOfferHistorySchema.pre('save', async function () {
    const snap = this.configSnapshot;
    if (!isObj(snap) || !(this.isNew || this.isModified('configSnapshot'))) return;

    const soId = String(this.superOfferId || snap.superOfferId || '').trim();
    if (!soId) return; // no offer id -> keep legacy behaviour

    if (!this.superOfferId) this.superOfferId = soId;
    await snapSvc().saveSnapshot({
        superOfferId: soId,
        userId: this.userId,
        userEmail: this.userEmail,
        packageName: this.packageName,
        appName: this.appName,
        snapshot: snap,
    });
    this.$locals.__soSnap = snap;
    this.configSnapshot = null;
});

superOfferHistorySchema.post('save', function (doc) {
    const snap = doc.$locals && doc.$locals.__soSnap;
    if (snap) {
        doc.set('configSnapshot', snap);
        doc.unmarkModified('configSnapshot');
        delete doc.$locals.__soSnap;
    }
});

async function redirectSnapshotUpdate() {
    const upd = this.getUpdate() || {};
    const holder = isObj(upd.$set) && 'configSnapshot' in upd.$set ? upd.$set : ('configSnapshot' in upd ? upd : null);
    if (!holder) return;
    const snap = holder.configSnapshot;
    if (!isObj(snap)) return;

    const filter = this.getFilter() || {};
    let soId = String(snap.superOfferId || (typeof filter.superOfferId === 'string' ? filter.superOfferId : '') || '').trim();
    if (!soId) {
        const one = await this.model.findOne(filter, { superOfferId: 1 }).lean();
        soId = String(one?.superOfferId || '').trim();
    }
    if (!soId) return; // keep legacy behaviour

    await snapSvc().saveSnapshot({ superOfferId: soId, snapshot: snap });
    holder.configSnapshot = null;
    this.setUpdate(upd);
}

superOfferHistorySchema.pre('updateOne', redirectSnapshotUpdate);
superOfferHistorySchema.pre('updateMany', redirectSnapshotUpdate);
superOfferHistorySchema.pre('findOneAndUpdate', redirectSnapshotUpdate);

superOfferHistorySchema.post(['find', 'findOne', 'findOneAndUpdate'], async function (res) {
    if (!res) return;
    try {
        await snapSvc().attachSnapshots(res);
    } catch (e) {
        console.error('⚠️ attachSnapshots failed:', e.message);
    }
});

module.exports =
    mongoose.models.SuperOfferHistory ||
    mongoose.model('SuperOfferHistory', superOfferHistorySchema);
