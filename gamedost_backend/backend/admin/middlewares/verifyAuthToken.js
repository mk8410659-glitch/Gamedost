const { getOrInitFirebase } = require('./firebase-helper');
const FirebaseService = require('../models/firebaseService');
const connectMongo = require('./connectMongo');

/**
 * Middleware to strictly verify Firebase Auth ID Token in Authorization header.
 * No fallback to x-user-id / user-id / req.body.userId is permitted.
 */
const verifyAuthToken = async (req, res, next) => {
    try {
        await connectMongo();
        const authHeader = req.headers.authorization || '';

        if (!authHeader.startsWith('Bearer ')) {
            return res.status(401).json({ success: false, message: 'Unauthorized: Bearer token required' });
        }

        const idToken = authHeader.slice(7).trim();
        if (!idToken) {
            return res.status(401).json({ success: false, message: 'Unauthorized: Empty Bearer token' });
        }

        const appName = req.body?.appName || req.query?.appName || process.env.DEFAULT_APP_NAME || '';
        let serviceDoc = await FirebaseService.findOne({ appName: appName.toLowerCase() }).lean();
        if (!serviceDoc) {
            serviceDoc = await FirebaseService.findOne().lean();
        }

        let adminApp;
        if (serviceDoc && serviceDoc.serviceAccount) {
            adminApp = getOrInitFirebase(serviceDoc.appName || appName, serviceDoc.serviceAccount);
        } else {
            const admin = require('firebase-admin');
            adminApp = admin.apps.length ? admin.app() : null;
        }

        if (!adminApp) {
            return res.status(503).json({ success: false, message: 'Authentication service unavailable' });
        }

        let decodedToken;
        try {
            decodedToken = await adminApp.auth().verifyIdToken(idToken);
        } catch (tokErr) {
            return res.status(401).json({ success: false, message: 'Unauthorized: Invalid or expired Firebase token' });
        }

        if (!decodedToken || !decodedToken.uid) {
            return res.status(401).json({ success: false, message: 'Unauthorized: Invalid token payload' });
        }

        req.user = decodedToken;
        req.userId = decodedToken.uid;

        // Security check: Verify if account is blocked for suspicious activity
        const User = require('../models/user');
        const userDoc = await User.findOne({ $or: [{ userId: req.userId }, { firebaseUid: req.userId }] }).select('isBlocked blockReason').lean();
        if (userDoc && userDoc.isBlocked) {
            return res.status(403).json({ success: false, isBlocked: true, blockReason: userDoc.blockReason || '', message: 'Account blocked due to suspicious activity' });
        }

        return next();
    } catch (err) {
        console.error('❌ Auth Middleware Error:', err.message);
        return res.status(401).json({ success: false, message: 'Unauthorized: Authentication failed' });
    }
};

module.exports = verifyAuthToken;
