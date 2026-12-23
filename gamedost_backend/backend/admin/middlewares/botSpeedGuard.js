const cacheService = require('../../services/cacheService');
const User = require('../models/user');
const SuspiciousActivity = require('../models/suspiciousActivity');

/**
 * Bot Speed Guard Middleware
 * Rejects rapid-fire gem/coin claim requests (< minIntervalMs) so coins/gems
 * are never accepted at bot speed, and logs repeat offenders to Unusual Activity
 * Monitoring (SuspiciousActivity) without auto-blocking the account.
 */
const botSpeedGuard = ({ minIntervalMs = 2000, maxStrikes = 3, strikeWindowSeconds = 60, actionLabel = 'reward_claim' } = {}) => {
    return async (req, res, next) => {
        try {
            const userId = String(req.userId || req.body?.userId || req.headers['x-user-id'] || req.headers['user-id'] || '').trim();
            if (!userId) return next();

            const now = Date.now();
            const lastKey = `speed_guard:last:${userId}`;
            const strikeKey = `speed_guard:strikes:${userId}`;

            const lastTsRaw = await cacheService.get(lastKey);
            const lastTs = lastTsRaw ? Number(lastTsRaw) : 0;

            // Update timestamp immediately to block concurrent/sub-second bursts
            await cacheService.set(lastKey, String(now), Math.max(10, Math.ceil(minIntervalMs / 1000) + 5));

            if (lastTs > 0 && (now - lastTs) < minIntervalMs) {
                const prevStrikes = Number(await cacheService.get(strikeKey)) || 0;
                const strikes = prevStrikes + 1;
                await cacheService.set(strikeKey, String(strikes), strikeWindowSeconds);

                if (strikes >= maxStrikes) {
                    // Log to Unusual Activity Monitoring (SuspiciousActivity) without blocking user
                    try {
                        const userDoc = await User.findOne({ userId }).select('appName email').lean();
                        await SuspiciousActivity.findOneAndUpdate(
                            { appName: userDoc?.appName || 'gamedost', userId },
                            {
                                $set: {
                                    email: userDoc?.email || '',
                                    lastUpdated: new Date(),
                                },
                                $setOnInsert: {
                                    isBlocked: false
                                },
                                $push: {
                                    activities: {
                                        type: 'BOT_SPEED_EXPLOIT',
                                        details: `Rapid ${actionLabel} (${now - lastTs}ms interval, ${strikes} strikes)`,
                                        coinValue: Number(req.body?.coins || req.body?.gems || 0),
                                        detectedAt: new Date()
                                    }
                                }
                            },
                            { upsert: true }
                        );
                    } catch (_) {}
                }

                return res.status(429).json({
                    success: false,
                    message: 'Too fast! Please wait a couple of seconds before claiming again.'
                });
            }

            return next();
        } catch (err) {
            console.error('⚠️ botSpeedGuard error:', err.message);
            return next();
        }
    };
};

module.exports = botSpeedGuard;
