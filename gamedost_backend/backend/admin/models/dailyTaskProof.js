const mongoose = require('mongoose');

const dailyTaskProofSchema = new mongoose.Schema({
    userId: {
        type: String,
        required: true,
        index: true,
    },
    userEmail: {
        type: String,
        default: '',
    },
    appName: {
        type: String,
        default: 'GameDost',
        index: true,
    },
    offerId: {
        type: String,
        required: true,
        index: true,
    },
    offerName: {
        type: String,
        default: '',
    },
    eventId: {
        type: String,
        default: '',
    },
    eventName: {
        type: String,
        default: '',
    },
    coins: {
        type: Number,
        default: 0,
    },
    imageUrl: {
        type: String,
        required: true,
    },
    status: {
        type: String,
        enum: ['pending', 'approved', 'rejected', 'rejected_final'],
        default: 'pending',
        index: true,
    },
    rejectionReason: {
        type: String,
        default: '',
    },
    reviewedAt: {
        type: Date,
        default: null,
    },
    reviewedBy: {
        type: String,
        default: null,
    },
    autoApproveAt: {
        type: Date,
        default: null,
        index: true,
    },
}, { timestamps: true });

dailyTaskProofSchema.index({ userId: 1, offerId: 1, createdAt: -1 });
dailyTaskProofSchema.index({ offerId: 1, status: 1, createdAt: -1 });

module.exports = mongoose.model('DailyTaskProof', dailyTaskProofSchema);

