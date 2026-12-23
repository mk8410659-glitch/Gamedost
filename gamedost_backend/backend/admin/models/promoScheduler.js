const mongoose = require('mongoose');

const promoSchedulerSchema = new mongoose.Schema({
    appName: { type: String, required: true, unique: true, trim: true },
    enabled: { type: Boolean, default: false },
    scheduleTime: { type: String, default: '18:00' }, // HH:mm in IST
    codePrefix: { type: String, default: 'EG2' },
    reward: { type: Number, default: 50, min: 1 },
    maxRedemptions: { type: Number, default: 100, min: 1 },

    installRequired: { type: Boolean, default: false },
    timerSeconds: { type: Number, default: 30 },
    targetPackage: { type: String, default: '' },
    installUrl: { type: String, default: '' },
    enable2x: { type: Boolean, default: false },
    adProvider: { type: String, default: 'rewarded' },
    instructions: { type: String, default: '' },
    expiryHours: { type: Number, default: 0 },
    expiresAt: { type: Date, default: null },

    telegramBotToken: { type: String, default: '' },
    telegramChatId: { type: String, default: '' },
    messageTemplate: {
        type: String,
        default: '🎁 New Promo Code Alert!\n\n🔑 Code: {code}\n🪙 Reward: {coins} Coins\n👥 Valid for: First {maxUsers} Users\n\nRedeem now in Game Dost app!'
    },

    lastRunDateStr: { type: String, default: '' },
    lastGeneratedCode: { type: String, default: '' },
    lastRunStatus: { type: String, default: '' },
    lastRunMessage: { type: String, default: '' },
    lastRunAt: { type: Date, default: null },
}, { timestamps: true });

module.exports = mongoose.models.PromoScheduler || mongoose.model('PromoScheduler', promoSchedulerSchema);
