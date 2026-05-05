'use strict';

/**
 * WristTryOn / config.js
 *
 * Uses BNBHands nails prefab for neural-network hand/nail segmentation.
 *
 * Public JS API (called from Swift via callJsMethod / evalJs):
 *
 *   ── Nails ──
 *   applyNailColor(colorStr)  – "R G B A" colour string, applied to nails
 *   setNailGloss(value)       – gloss 0-60
 *   clearNails()              – remove nail colour
 *
 *   ── Bracelets ──
 *   applyBracelet(styleName)  – tells JS a bracelet is worn (overlay in Swift)
 *   clearBracelet()           – removes bracelet state
 *
 *   ── Query ──
 *   getHandState()            – JSON { detected, nailsActive, braceletActive, braceletStyle }
 *   clear()                   – clears everything
 */

// ── State ────────────────────────────────────────────────────────────────────

var Nails = null;
var nails = null;
var _nailsActive     = false;
var _braceletActive  = false;
var _braceletStyle   = '';
var _handDetected    = false;

// ── Load nails prefab ────────────────────────────────────────────────────────

try {
    // Load the nails prefab from BNBHands framework
    bnb.scene.addPrefab('/bnb_prefabs/nails');
    var nailsModule = require('/bnb_prefabs/nails/config.js');
    Nails = nailsModule.Nails;
    nails = new Nails();
    bnb.log('[WristTryOn] Nails prefab loaded OK');
} catch (e) {
    bnb.log('[WristTryOn] Nails prefab load failed: ' + e);
    // Fallback: try enabling hand skeleton at least
    try {
        bnb.scene.enableRecognizerFeature(bnb.FeatureID.HAND_SKELET);
    } catch (e2) {
        bnb.log('[WristTryOn] Fallback also failed: ' + e2);
    }
}

// ── Per-frame hand detection ─────────────────────────────────────────────────

try {
    bnb.eventListener.on('onUpdate', function () {
        try {
            var root = bnb.scene.getRoot();
            if (root) {
                var tracker = root.findChildByName('nails_tracker');
                _handDetected = !!tracker;
            }
        } catch (ex) {}
    });
} catch (e) {}

// ── Helpers ──────────────────────────────────────────────────────────────────

function _applyColor(colorStr, gloss) {
    if (nails) {
        try { nails.color(colorStr); } catch (e) {}
        try { nails.gloss(gloss);    } catch (e) {}
    } else {
        try {
            var p = colorStr.split(' ').map(function (s) { return parseFloat(s); });
            var cp = new bnb.FeatureParameter(p[0], p[1], p[2], p[3] || 1);
            var gp = new bnb.FeatureParameter(gloss, 0, 0, 0);
            bnb.scene.enableRecognizerFeature(bnb.FeatureID.NAILS);
            bnb.scene.addFeatureParam(bnb.FeatureID.NAILS, [cp, gp]);
        } catch (e) {}
    }
}

function _clearNailsInternal() {
    if (nails) {
        try { nails.clear(); } catch (e) {}
    } else {
        try { bnb.scene.disableRecognizerFeature(bnb.FeatureID.NAILS); } catch (e) {}
    }
}

// ── Nail API ─────────────────────────────────────────────────────────────────

/**
 * Called from Swift: callJsMethod("applyNailColor", "R G B A")
 * Applies the colour to nails via the BNBHands nails prefab.
 */
function applyNailColor(colorStr) {
    _nailsActive = true;
    _applyColor(colorStr, 30);
    bnb.log('[WristTryOn] applyNailColor: ' + colorStr);
    return 'ok';
}

/** Called from Swift: callJsMethod("setNailGloss", "30") */
function setNailGloss(value) {
    var g = parseFloat(value) || 0;
    if (nails) { try { nails.gloss(g); } catch (e) {} }
    return 'ok';
}

/** Called from Swift: callJsMethod("clearNails", "") */
function clearNails() {
    _nailsActive = false;
    _clearNailsInternal();
    bnb.log('[WristTryOn] clearNails');
    return 'ok';
}

// ── Bracelet API ─────────────────────────────────────────────────────────────
// The 2D bracelet/watch overlay is rendered by Swift using CoreGraphics.
// config.js only tracks state so getHandState() reports it back.

/** Called from Swift: callJsMethod("applyBracelet", styleName) */
function applyBracelet(style) {
    _braceletActive = true;
    _braceletStyle  = style;
    bnb.log('[WristTryOn] applyBracelet: ' + style);
    return 'ok';
}

/** Called from Swift: callJsMethod("clearBracelet", "") */
function clearBracelet() {
    _braceletActive = false;
    _braceletStyle  = '';
    bnb.log('[WristTryOn] clearBracelet');
    return 'ok';
}

// ── Combined clear ───────────────────────────────────────────────────────────

function clear() {
    clearNails();
    clearBracelet();
    return 'ok';
}

// ── Query ────────────────────────────────────────────────────────────────────

function getHandState() {
    return JSON.stringify({
        detected:       _handDetected,
        nailsActive:    _nailsActive,
        braceletActive: _braceletActive,
        braceletStyle:  _braceletStyle
    });
}

// Legacy compat shims
function applyAccessory(s) { return applyBracelet(s); }
function showItem(n)       { return applyBracelet(n); }
function clearItem()       { return clear(); }
