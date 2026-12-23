const mongoose = require('mongoose');

const adminAuditLogSchema = new mongoose.Schema({
    adminId: { type: String, default: '', index: true },
    adminName: { type: String, default: 'Admin' },
    adminEmail: { type: String, default: '', index: true },
    adminRole: { type: String, default: 'admin' },
    method: { type: String, required: true },
    path: { type: String, required: true, index: true },
    action: { type: String, required: true },
    details: { type: mongoose.Schema.Types.Mixed, default: {} },
    statusCode: { type: Number, default: 200 },
    ipAddress: { type: String, default: '' },
    createdAt: { type: Date, default: Date.now, index: true },
}, { timestamps: false });

adminAuditLogSchema.index({ createdAt: -1 });

module.exports = mongoose.model('AdminAuditLog', adminAuditLogSchema);
