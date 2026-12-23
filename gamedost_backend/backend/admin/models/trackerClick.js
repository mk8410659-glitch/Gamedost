const mongoose = require('mongoose');

const trackerClickSchema = new mongoose.Schema({
    referCode: { type: String, required: true, index: true },
    publisherUid: { type: String, default: '' },
    gaid: { type: String, default: '', index: true },
    ip: { type: String, default: '' },
    status: { type: String, enum: ['pending', 'attributed'], default: 'pending', index: true },
    attributedUserId: { type: String, default: null },
    attributedAt: { type: Date, default: null },
    postbackStatus: { type: String, enum: ['none', 'sent', 'failed'], default: 'none' },
    postbackResponseCode: { type: Number, default: null },
    postbackResponseBody: { type: String, default: null },
    postbackUrl: { type: String, default: null },
    postbackSentAt: { type: Date, default: null }
}, { timestamps: true });

trackerClickSchema.index({ referCode: 1, gaid: 1, status: 1 });
trackerClickSchema.index({ createdAt: -1 });

module.exports = mongoose.models.TrackerClick || mongoose.model('TrackerClick', trackerClickSchema);
