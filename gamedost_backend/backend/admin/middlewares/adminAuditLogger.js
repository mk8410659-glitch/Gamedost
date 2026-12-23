const AdminAuditLog = require('../models/adminAuditLog');

const REDACT_KEYS = new Set([
    'password',
    'newPassword',
    'confirmPassword',
    'token',
    'adminToken',
    'secret',
    'apiKey',
    'oneSignalApiKey',
    'privateKey',
    'serviceAccount',
    'clientPrivateKeyEncrypted',
]);

function sanitizeAuditValue(value, depth = 0) {
    if (value === null || value === undefined) return value;
    if (depth > 4) return '[Truncated]';
    if (typeof value === 'string') {
        if (value.startsWith('data:image/') || value.length > 500) {
            return `[String(${value.length} chars)]`;
        }
        return value;
    }
    if (typeof value !== 'object') return value;
    if (Array.isArray(value)) {
        const sliced = value.slice(0, 20).map((item) => sanitizeAuditValue(item, depth + 1));
        if (value.length > 20) sliced.push(`[+${value.length - 20} more]`);
        return sliced;
    }
    const out = {};
    for (const [k, v] of Object.entries(value)) {
        if (REDACT_KEYS.has(k) || /password|secret|token|privatekey/i.test(k)) {
            out[k] = '[REDACTED]';
        } else {
            out[k] = sanitizeAuditValue(v, depth + 1);
        }
    }
    return out;
}

function deriveActionLabel(method, reqPath) {
    const cleanPath = String(reqPath || '').split('?')[0];
    if (cleanPath.includes('/admin-manager/add')) return 'Add Admin';
    if (cleanPath.includes('/admin-manager/edit')) return 'Edit Admin';
    if (cleanPath.includes('/admin-manager/delete')) return 'Delete Admin';
    if (cleanPath.includes('/app-data-config')) return 'Update App Config';
    if (cleanPath.includes('/handle-payout')) return 'Handle Payout';
    if (cleanPath.includes('/update-user-data')) return 'Update User Data';
    if (cleanPath.includes('/toggle-account-deleted')) return 'Toggle Account Deleted';
    if (cleanPath.includes('/delete-user-account') || cleanPath.includes('/wipe-user-data') || cleanPath.includes('/bulk-delete-users')) return 'Delete User Data';
    if (cleanPath.includes('/unusual-activity')) return 'Unusual Activity Action';
    if (cleanPath.includes('/play-games')) return `${method === 'DELETE' ? 'Delete' : 'Save'} Play Game`;
    if (cleanPath.includes('/daily-task')) return 'Update Daily Task';
    if (cleanPath.includes('/super-offer')) return 'Super Offer Action';
    if (cleanPath.includes('/wallet-catalog')) return 'Update Wallet Catalog';
    if (cleanPath.includes('/giveaway')) return 'Update Giveaway';
    if (cleanPath.includes('/promo')) return 'Update Promo';
    if (cleanPath.includes('/send-notification')) return 'Send Notification';
    const segs = cleanPath.replace(/^\/+|\/+$/g, '').split('/').filter(Boolean);
    const label = segs.slice(0, 2).join(' ').replace(/[-_]/g, ' ');
    return label ? `${method} ${label}` : `${method} Admin Action`;
}

const READ_ONLY_POST_EXACT = new Set([
    '/login',
    '/logout',
    '/dashboard-home-stats',
    '/check-app-stats',
    '/pending-payout-requests',
    '/getPromoCodes',
    '/daily-task-stats',
    '/read-earn-stats',
    '/api/promoters/profit-loss',
]);

const READ_ONLY_POST_PATTERN = /(\/stats|\/list|\/summary|\/lookup|\/search|\/preview|\/export|\/ping|\/audit-logs)(\/|$)/i;
const READ_ONLY_GET_STYLE_PATTERN = /^\/(get|fetch|list|check)-/i;

function isReadOnlyAdminPost(reqPath) {
    const clean = String(reqPath || '').split('?')[0];
    if (READ_ONLY_POST_EXACT.has(clean)) return true;
    if (READ_ONLY_POST_PATTERN.test(clean)) return true;
    const firstSeg = '/' + (clean.replace(/^\/+/, '').split('/')[0] || '');
    if (READ_ONLY_GET_STYLE_PATTERN.test(firstSeg)) return true;
    return false;
}

function adminAuditLogger(req, res, next) {
    const method = String(req.method || 'GET').toUpperCase();
    if (!['POST', 'PUT', 'PATCH', 'DELETE'].includes(method)) {
        return next();
    }

    const reqPath = String(req.originalUrl || req.path || '').split('?')[0];
    if (isReadOnlyAdminPost(reqPath)) {
        return next();
    }

    const bodySnapshot = sanitizeAuditValue(req.body || {});
    const querySnapshot = req.query && Object.keys(req.query).length > 0 ? sanitizeAuditValue(req.query) : null;

    res.on('finish', () => {
        try {
            if (!req.admin) return;
            const statusCode = Number(res.statusCode) || 200;
            if (statusCode >= 500) return;

            const details = {};
            if (bodySnapshot && typeof bodySnapshot === 'object' && Object.keys(bodySnapshot).length > 0) {
                details.body = bodySnapshot;
            }
            if (querySnapshot) {
                details.query = querySnapshot;
            }

            const rawIp = req.headers['x-forwarded-for'] || req.ip || req.socket?.remoteAddress || '';
            const ipAddress = String(rawIp).split(',')[0].trim();

            AdminAuditLog.create({
                adminId: String(req.admin._id || ''),
                adminName: String(req.admin.name || 'Admin'),
                adminEmail: String(req.admin.email || ''),
                adminRole: String(req.admin.role || 'admin'),
                method,
                path: reqPath,
                action: deriveActionLabel(method, reqPath),
                details,
                statusCode,
                ipAddress,
                createdAt: new Date(),
            }).catch((err) => {
                console.error('⚠️ AdminAuditLog save error:', err.message);
            });
        } catch (err) {
            console.error('⚠️ AdminAuditLog finish hook error:', err.message);
        }
    });

    return next();
}

module.exports = { adminAuditLogger };
