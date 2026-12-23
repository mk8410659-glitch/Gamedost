const mongoose = require('mongoose');

const trackMyUserEventLogSchema = new mongoose.Schema({
    userId: { type: String, default: '', index: true },
    screenName: { type: String, default: '', index: true },
    actionName: { type: String, default: '', index: true },
    eventCode: { type: String, required: true, index: true },
    status: { type: String, enum: ['success', 'failed'], default: 'success', index: true },
    errorMessage: { type: String, default: '' },
    revenue: { type: Number, default: null },
    createdAt: { type: Date, default: Date.now, index: true },
}, { timestamps: true });

module.exports = mongoose.models.TrackMyUserEventLog || mongoose.model('TrackMyUserEventLog', trackMyUserEventLogSchema);
