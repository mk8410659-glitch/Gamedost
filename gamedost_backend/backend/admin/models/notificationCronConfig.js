const mongoose = require('mongoose');

const notificationItemSchema = new mongoose.Schema({
    category: {
        type: String,
        enum: ['morning', 'afternoon', 'evening', 'night', 'general'],
        default: 'general'
    },
    title: { type: String, required: true, trim: true },
    body: { type: String, required: true, trim: true },
    enabled: { type: Boolean, default: true },
}, { _id: true });

const linkNotificationItemSchema = new mongoose.Schema({
    title: { type: String, required: true, trim: true },
    body: { type: String, required: true, trim: true },
    buttonText: { type: String, default: '', trim: true },
    enabled: { type: Boolean, default: true },
}, { _id: true });

const notificationCronConfigSchema = new mongoose.Schema({
    key: { type: String, required: true, unique: true, default: 'pushCronConfig' },
    enabled: { type: Boolean, default: true },
    cronPattern: { type: String, default: '0 */3 * * *' },
    notifications: { type: [notificationItemSchema], default: [] },
    lastSentTitle: { type: String, default: '' },
    lastSentAt: { type: Date, default: null },

    // Section 2: Bulk Link Notifications (alternates with Normal when both are ON)
    linkSection: {
        enabled: { type: Boolean, default: false },
        cronPattern: { type: String, default: '0 */3 * * *' },
        links: { type: [String], default: [] },
        notifications: { type: [linkNotificationItemSchema], default: [] },
        lastSentTitle: { type: String, default: '' },
        lastSentLink: { type: String, default: '' },
        lastSentAt: { type: Date, default: null },
    },
    lastCronSource: { type: String, default: 'link' }, // 'normal' | 'link'
}, { timestamps: true });

module.exports = mongoose.models.NotificationCronConfig || mongoose.model('NotificationCronConfig', notificationCronConfigSchema);
