const mongoose = require('mongoose');

const promoCodeSchema = new mongoose.Schema({
    appName: { type: String, required: true, default: '' },
    code: { type: String, required: true, index: true },
    reward: { type: Number, required: true, default: 0 },
    maxRedemptions: { type: Number, required: true, default: 0 },
    redeemedCount: { type: Number, default: 0 },
    currentUses: { type: Number, default: 0 },
    usedUsers: [{ type: String }],
    active: { type: Boolean, default: true },

    // 🚀 Super Offer Step 1 style Install & Timer Verification Fields
    installRequired: { type: Boolean, default: false },
    timerSeconds: { type: Number, default: 30 },
    targetPackage: { type: String, default: '' },
    installUrl: { type: String, default: '' },
    enable2x: { type: Boolean, default: false },
    adProvider: { type: String, default: 'rewarded' }, // 'rewarded', 'interstitial', 'applovin', 'admob', 'unity', 'custom', 'none'
    instructions: { type: String, default: '' },
    expiresAt: { type: Date, default: null },

    createdAt: { type: Date, default: Date.now }
}, { timestamps: true });

promoCodeSchema.index({ appName: 1, code: 1 }, { unique: true });

module.exports = mongoose.models.PromoCode || mongoose.model('PromoCode', promoCodeSchema);
