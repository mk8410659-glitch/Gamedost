const mongoose = require('mongoose');

const developerApiKeySchema = new mongoose.Schema({
    name: { type: String, required: true },
    apiKey: { type: String, required: true, unique: true },
    scopes: [{ 
        type: String 
    }],
    isActive: { type: Boolean, default: true },
    allowedIps: [{ 
        type: String 
    }],
    usageCount: { type: Number, default: 0 },
    lastUsedAt: { type: Date, default: null },
    lastUsedIp: { type: String, default: null }
}, { timestamps: true });

module.exports = mongoose.models.DeveloperApiKey || mongoose.model('DeveloperApiKey', developerApiKeySchema);
