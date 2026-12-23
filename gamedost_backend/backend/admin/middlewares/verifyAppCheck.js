const { getOrInitFirebase } = require('./firebase-helper');
const FirebaseService = require('../models/firebaseService');
const connectMongo = require('./connectMongo');

/**
 * Firebase App Check (Play Integrity) Verification Middleware.
 * - Always rejects invalid/forged X-Firebase-AppCheck tokens with 401.
 * - When ENFORCE_APP_CHECK=true in environment, missing tokens are also rejected with 401.
 */
const verifyAppCheck = async (req, res, next) => {
    try {
        const appCheckToken = req.headers['x-firebase-appcheck'];
        const enforce = String(process.env.ENFORCE_APP_CHECK || '').toLowerCase() === 'true';

        if (!appCheckToken) {
            if (enforce) {
                return res.status(401).json({
                    success: false,
                    message: 'Unauthorized: App Check verification required'
                });
            }
            return next();
        }

        await connectMongo();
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

        if (!adminApp || typeof adminApp.appCheck !== 'function') {
            if (enforce) {
                return res.status(503).json({ success: false, message: 'App Check service unavailable' });
            }
            return next();
        }

        await adminApp.appCheck().verifyToken(String(appCheckToken).trim());
        return next();
    } catch (err) {
        console.error('❌ App Check verification failed:', err.message);
        return res.status(401).json({
            success: false,
            message: 'Unauthorized: Invalid App Check token'
        });
    }
};

module.exports = verifyAppCheck;
