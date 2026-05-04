'use strict';

/**
 * WristTryOn / config.js
 *
 * Uses BNBHands nails prefab for hand-tracked accessory rendering.
 * The Banuba engine performs neural-network hand segmentation and renders
 * colored overlays on the detected nails area in real time.
 *
 * Public JS API (called from Swift via callJsMethod / evalJs):
 *   applyAccessory(style)   – apply a bracelet/watch colour to nails
 *   clear()                 – remove all effects
 *   getHandState()          – returns JSON { detected, nailsActive }
 */

// ── Imports ──────────────────────────────────────────────────────────────────

var Nails = null;
var nails = null;
var _nailsActive = false;
var _handDetected = false;
var _currentStyle = '';

// Try loading nails prefab from BNBHands framework resources
try {
    var nailsModule = require('/bnb_prefabs/nails/scripts/index.js');
    Nails = nailsModule.Nails;
    nails = new Nails();
    bnb.log('[WristTryOn] Nails prefab loaded successfully');
} catch (e) {
    bnb.log('[WristTryOn] Nails prefab load failed: ' + e);
    // Fallback: try direct bnb.scene API
    try {
        bnb.scene.enableRecognizerFeature(bnb.FeatureID.HAND_SKELET);
        bnb.log('[WristTryOn] Hand skeleton recognizer enabled');
    } catch (e2) {
        bnb.log('[WristTryOn] Hand skeleton enable failed: ' + e2);
    }
}

// ── Per-frame update ─────────────────────────────────────────────────────────
// Use the Banuba event system for per-frame callbacks (from timers.js pattern)

try {
    bnb.eventListener.on('onUpdate', function () {
        // Check if nails tracker entity is active / visible
        try {
            var root = bnb.scene.getRoot();
            if (root) {
                var tracker = root.findChildByName('nails_tracker');
                if (tracker) {
                    _handDetected = true;
                } else {
                    _handDetected = false;
                }
            }
        } catch (ex) {
            // Entity lookup failed – hand state unknown
        }
    });
} catch (e) {
    bnb.log('[WristTryOn] onUpdate listener setup failed: ' + e);
}

// ── Colour mapping ───────────────────────────────────────────────────────────
// Each accessory style maps to a colour applied to the nails.

var _accessoryColors = {
    'watch':      { color: '0.83 0.68 0.21 0.85', gloss: 40 },  // gold
    'bracelet1':  { color: '0.75 0.75 0.75 0.85', gloss: 35 },  // silver
    'bracelet2':  { color: '0.94 0.50 0.35 0.80', gloss: 25 },  // coral
    'bracelet3':  { color: '0.36 0.07 0.97 0.80', gloss: 45 },  // purple
};

// ── Public API ───────────────────────────────────────────────────────────────

/** Called from Swift: callJsMethod("applyAccessory", styleName) */
function applyAccessory(style) {
    _currentStyle = style;
    _nailsActive = true;

    var cfg = _accessoryColors[style];
    if (!cfg) {
        cfg = { color: '0.83 0.68 0.21 0.85', gloss: 40 }; // default gold
    }

    if (nails) {
        try {
            nails.color(cfg.color);
            nails.gloss(cfg.gloss);
            bnb.log('[WristTryOn] Applied accessory: ' + style);
        } catch (e) {
            bnb.log('[WristTryOn] nails.color failed: ' + e);
        }
    } else {
        // Fallback: try direct feature param
        try {
            var parts = cfg.color.split(' ').map(function (s) { return parseFloat(s); });
            var colorParam = new bnb.FeatureParameter(parts[0], parts[1], parts[2], parts[3] || 1);
            var glossParam = new bnb.FeatureParameter(cfg.gloss, 0, 0, 0);
            bnb.scene.enableRecognizerFeature(bnb.FeatureID.NAILS);
            bnb.scene.addFeatureParam(bnb.FeatureID.NAILS, [colorParam, glossParam]);
            bnb.log('[WristTryOn] Applied via direct feature param');
        } catch (e) {
            bnb.log('[WristTryOn] direct feature param failed: ' + e);
        }
    }

    // Also send effect event to Swift
    try {
        bnb.meshfxApi.effectEvent('accessory_applied', style);
    } catch (e) {}

    return 'ok';
}

/** Called from Swift: callJsMethod("clear", "") */
function clear() {
    _currentStyle = '';
    _nailsActive = false;

    if (nails) {
        try {
            nails.clear();
        } catch (e) {}
    } else {
        try {
            bnb.scene.disableRecognizerFeature(bnb.FeatureID.NAILS);
        } catch (e) {}
    }

    try {
        bnb.meshfxApi.effectEvent('accessory_cleared', '');
    } catch (e) {}

    return 'ok';
}

/**
 * Called from Swift: evalJs("getHandState()")
 * Returns JSON indicating whether a hand is currently detected
 * and whether nails colouring is active.
 */
function getHandState() {
    return JSON.stringify({
        detected: _handDetected,
        nailsActive: _nailsActive,
        style: _currentStyle
    });
}

// Legacy compat shims
function showItem(name)  { return applyAccessory(name); }
function clearItem()     { return clear(); }
