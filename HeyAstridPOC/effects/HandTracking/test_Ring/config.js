bnb.scene.enableRecognizerFeature(bnb.FeatureID.RING);

// First parameter: finger index (0 = index finger, 1 = middle finger)
let param = new bnb.FeatureParameter(0,0,0,0);
bnb.scene.addFeatureParam(bnb.FeatureID.RING, [param]);

// Hide hand skeleton landmarks - only show the ring
try {
    let handEntity = bnb.scene.getRoot().findChildByName('hand_tracker');
    if (handEntity) {
        let hand = handEntity.findChildByName('hand');
        if (hand) {
            hand.setActive(false);
        }
    }
} catch (e) {
    bnb.log('[Ring] Could not hide hand skeleton: ' + e);
}
