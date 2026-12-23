const mongoose = require('mongoose');

const milestoneSchema = new mongoose.Schema({
    count: { type: Number, required: true, min: 1 },
    eventCode: { type: String, required: true, trim: true }
}, { _id: false });

const eventMappingSchema = new mongoose.Schema({
    screenName: { type: String, required: true, trim: true },
    actionName: { type: String, required: true, trim: true },
    eventCode: { type: String, default: '', trim: true },
    isEnabled: { type: Boolean, default: true },
    mode: { type: String, enum: ['single', 'milestones'], default: 'single' },
    triggerCount: { type: Number, default: 1, min: 1 },
    milestones: [milestoneSchema],
    triggerMilestones: [{ type: Number }],
    triggerType: { type: String, enum: ['every', 'once'], default: 'every' },
    description: { type: String, default: '', trim: true },
    createdAt: { type: Date, default: Date.now },
    updatedAt: { type: Date, default: Date.now }
});

const trackMyUserConfigSchema = new mongoose.Schema({
    key: { type: String, default: 'trackMyUserConfig', unique: true },
    sdkKey: { type: String, default: 'd016cd70-28c4-4644-a8e5-c0dd2029118f', trim: true },
    isEnabled: { type: Boolean, default: true },
    events: [eventMappingSchema],
}, { timestamps: true, strict: false });

module.exports = mongoose.model('TrackMyUserConfig', trackMyUserConfigSchema);
