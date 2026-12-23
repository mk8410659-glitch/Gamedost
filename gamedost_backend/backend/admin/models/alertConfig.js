const mongoose = require('mongoose');

const alertConfigSchema = new mongoose.Schema({
    key: { type: String, required: true, unique: true, default: 'alertsConfig' },
    telegramBotToken: { type: String, default: '' },
    telegramChatId: { type: String, default: '' },
    alerts: {
        dailyTaskAdded: { type: Boolean, default: false },
        pendingPaymentsCleared: { type: Boolean, default: false },
        maintenanceToggled: { type: Boolean, default: false },
        appUpdatePublished: { type: Boolean, default: false },
    },
    templates: {
        dailyTaskAdded: { type: String, default: '' },
        pendingPaymentsCleared: { type: String, default: '' },
        maintenanceToggled: { type: String, default: '' },
        appUpdatePublished: { type: String, default: '' },
    },
    lastAlertAt: { type: Date, default: null },
    lastAlertType: { type: String, default: '' },
    lastAlertStatus: { type: String, default: '' },
    lastAlertMessage: { type: String, default: '' },
}, { timestamps: true });

module.exports = mongoose.models.AlertConfig || mongoose.model('AlertConfig', alertConfigSchema);
