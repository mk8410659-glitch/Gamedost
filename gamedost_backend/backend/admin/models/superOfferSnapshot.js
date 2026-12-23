const mongoose = require('mongoose');

/**
 * SuperOfferSnapshot
 * Single source of truth for the frozen Super Offer config of every user unlock.
 * One document per offer session (superOfferId).
 */
const superOfferSnapshotSchema = new mongoose.Schema({
    superOfferId: {
        type: String,
        required: true,
        unique: true,
        index: true,
    },
    userId: {
        type: String,
        default: '',
        index: true,
    },
    userEmail: {
        type: String,
        default: '',
    },
    packageName: {
        type: String,
        default: '',
    },
    appName: {
        type: String,
        default: '',
    },
    status: {
        type: String,
        // active    = unlocked, Step 1 in progress (user is locked to this snapshot)
        // pending   = Step 1 claimed, usage steps / screenshot proof still remaining
        // completed = whole offer finished
        // expired   = unlock reset (new day / new unlock) without finishing
        // removed   = offer removed / app uninstalled
        enum: ['active', 'pending', 'completed', 'removed', 'expired'],
        default: 'active',
        index: true,
    },
    gemsDeducted: {
        type: Number,
        default: 0,
    },
    activeMethod: {
        type: Number,
        default: null,
        index: true,
    },
    snapshot: {
        type: mongoose.Schema.Types.Mixed,
        default: null,
    },
    unlockedAt: {
        type: Date,
        default: null,
    },
    closedAt: {
        type: Date,
        default: null,
    },
}, { timestamps: true, minimize: false });

superOfferSnapshotSchema.index({ userId: 1, status: 1, updatedAt: -1 });

module.exports =
    mongoose.models.SuperOfferSnapshot ||
    mongoose.model('SuperOfferSnapshot', superOfferSnapshotSchema);
