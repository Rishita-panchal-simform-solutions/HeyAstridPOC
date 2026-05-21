# AR Try-On Debug Testing Guide

This guide provides test scenarios for validating the enhanced debug information in the AR Try-On view across various environmental conditions.

## Debug Panel Overview

The debug panel displays the following information:
1. **Latency/Performance Timing** - Total processing time and breakdown by component
2. **Lighting Condition** - Current light level (Very Low → Very Bright)
3. **Shadow Detection** - Shadow presence, intensity, and asymmetry between cheeks
4. **Background Interference** - Object clutter and color cast detection
5. **Face/Skin Detection Status** - Face detection confidence, distance, centering
6. **Confidence Score** - Overall ML model confidence
7. **Processing Status** - Success/Partial/Fallback/Failed

## How to Access Debug Information

### Live Debug Overlay
1. Open the AR Try-On view
2. Tap the 🐜 (ant) icon in the top bar to toggle the live debug overlay
3. The overlay shows real-time metrics updating with each captured frame

### Full Frame Debug Sheet
1. Tap the 📷 (camera viewfinder) icon to capture a frame
2. The debug sheet opens with full analysis including:
   - **Overview** tab: Captured frame, cheek regions, final result
   - **ML Pipeline** tab: RGB → Lab → ITA → ML inference details
   - **Environment** tab: Lighting, shadow, background analysis
   - **Performance** tab: Timing breakdown for each processing step

---

## Test Scenarios

### 1. Low Light Environment

**Setup:**
- Dim room lighting or evening indoor setting
- Avoid direct light sources pointing at the face

**Expected Debug Values:**
- Lighting: "Low Light" or "Very Low Light"
- Lighting icon: 🌙 (moon icons)
- Color: Orange or Red indicator
- Warning: "⚠️ Low Light detected - results may vary" or "⚠️ Very Low Light may affect accuracy"

**Expected Behavior per SRS:**
- App should still function in low light
- ML model should provide results (may show lower confidence)
- Consider using `Low Light → results may vary` in status message
- Shadow detection may be less accurate

**Validation Steps:**
1. Capture frame in low light
2. Check lighting condition shows "Low" or "Very Low"
3. Verify face detection still works
4. Note the confidence score (expect 50-70%)
5. Skin tone result should still be provided

---

### 2. Bright/High Light Environment

**Setup:**
- Outdoor daylight or bright indoor lighting
- Position near a window with natural light

**Expected Debug Values:**
- Lighting: "Bright" or "Very Bright / Overexposed"
- Lighting icon: ☀️ (sun icons)
- If overexposed: Warning about reducing direct light
- Shadow asymmetry may increase due to directional lighting

**Expected Behavior:**
- Normal operation in "Bright" conditions
- "Very Bright" may show warnings about overexposure
- Color sampling may show washed-out values (high RGB values)

**Validation Steps:**
1. Capture frame in bright light
2. Check lighting condition classification
3. If "Very Bright": Verify warning appears
4. Check RGB values aren't saturated (close to 255, 255, 255)
5. Note any color cast warnings

---

### 3. Shadow-Heavy Conditions

**Setup:**
- Single directional light source (lamp on one side)
- Half-lit face scenario
- Window light from the side

**Expected Debug Values:**
- Shadow Info:
  - `hasShadow: true`
  - `shadowIntensity: > 0.4` (significant)
  - `asymmetryScore: > 0.15` (one cheek darker)
  - `affectedArea: "Left cheek"` or `"Right cheek"`
- Warning: "⚠️ Significant shadow detected - may affect skin tone accuracy"

**Expected Behavior:**
- Shadow detection identifies the affected cheek
- Algorithm weights the brighter cheek more heavily (70/30 blend)
- Status message mentions uneven lighting

**Validation Steps:**
1. Position face with side lighting
2. Capture frame
3. Check shadow asymmetry score > 0.15
4. Verify left vs right cheek shadow levels differ
5. Note which cheek algorithm marked as shadowed

---

### 4. Multiple Objects/Background Clutter

**Setup:**
- Stand in front of a busy background
- Colorful posters, plants, or multiple objects behind you
- Avoid solid-color walls

**Expected Debug Values:**
- Background Info:
  - `hasInterference: true`
  - `edgePixelVariance: > 0.3`
  - `interferenceLevel: "Moderate"` or `"High"`
  - `estimatedObjectCount: 2-3+`
  - `faceBoundaryClarity: < 0.6`
- If background has strong color: `colorCastDetected: true`

**Expected Behavior:**
- Background analysis identifies clutter
- Warning if color cast is detected
- Face boundary clarity score decreases

**Validation Steps:**
1. Capture frame with busy background
2. Check edge pixel variance > 0.3
3. Verify estimated object count reflects complexity
4. Check if color cast warning appears for tinted backgrounds

---

### 5. Different Skin Tones

**Setup:**
- Test with users of different Fitzpatrick types (I-VI)
- Ensure consistent lighting across tests

**Expected Debug Values:**
- Different `fitzpatrickType` classifications (I through VI)
- Different `undertone` results (warm/cool/neutral)
- Lab color values vary:
  - Type I: Higher L* (>70), lower ITA angle (<20°)
  - Type VI: Lower L* (<45), higher ITA angle (>50°)
- Confidence should remain high (>70%) across skin tones

**Expected Behavior:**
- Accurate classification regardless of skin tone
- No bias toward certain skin tones
- Consistent confidence levels

**Validation Steps:**
1. Test with light skin tone user
2. Test with medium skin tone user  
3. Test with dark skin tone user
4. Compare confidence scores (should be similar)
5. Verify Fitzpatrick type matches expected range

---

### 6. Different Camera Distances

**Setup:**
- Test at various distances from camera
- Too close: Face fills >50% of frame
- Too far: Face fills <8% of frame
- Optimal: Face fills 15-40% of frame

**Expected Debug Values:**
- Face Detection Info:
  - `faceArea`: Percentage of frame occupied
  - `faceDistance`: "too_close", "optimal", or "too_far"
- Warning messages for non-optimal distances

**Expected Behavior:**
- Distance advice in status message
- Algorithm still works at sub-optimal distances
- Confidence may decrease at extremes

**Validation Steps:**
1. Hold phone very close to face (<12 inches)
   - Expect "too_close" classification
   - Warning about moving camera farther
2. Hold phone far away (>36 inches)
   - Expect "too_far" classification
   - Warning about moving camera closer
3. Hold at optimal distance (~18-24 inches)
   - Expect "optimal" classification
   - No distance warnings

---

## Performance Benchmarks

Expected timing breakdown for typical frame analysis:

| Component | Target | Acceptable | Slow |
|-----------|--------|------------|------|
| Total Latency | <50ms | <100ms | >200ms |
| Face Detection | <20ms | <40ms | >80ms |
| Landmark Detection | <10ms | <20ms | >50ms |
| Color Sampling | <15ms | <30ms | >60ms |
| Lab Conversion | <1ms | <2ms | >5ms |
| ML Inference | <10ms | <20ms | >50ms |
| Lighting Analysis | <5ms | <10ms | >20ms |
| Shadow Analysis | <2ms | <5ms | >10ms |
| Background Analysis | <5ms | <15ms | >30ms |

**FPS Estimate:**
- Excellent: 20+ FPS (50ms latency)
- Good: 10-20 FPS (50-100ms latency)
- Acceptable: 5-10 FPS (100-200ms latency)
- Poor: <5 FPS (>200ms latency)

---

## Quality Score Interpretation

The overall quality score combines multiple factors:

| Score | Grade | Meaning |
|-------|-------|---------|
| 80-100% | Excellent | Optimal conditions for analysis |
| 60-79% | Good | Minor issues, reliable results |
| 40-59% | Fair | Some issues affecting accuracy |
| 20-39% | Poor | Significant issues, results may be unreliable |
| 0-19% | Very Poor | Unable to perform accurate analysis |

**Score Components:**
- Lighting acceptable: +25%
- No shadow impact: +20%
- No background interference: +15%
- Face quality score: +25%
- Real-time performance: +10%
- Confidence: +5%

---

## Troubleshooting Common Issues

### Face Not Detected
- Check `faceDetected: false` in debug
- Ensure face is clearly visible
- Check lighting isn't too low
- Try repositioning face in frame

### Low Confidence Score
- Check lighting conditions
- Check shadow asymmetry
- Ensure face is well-centered
- Verify distance is optimal

### Inconsistent Results
- Wait for camera to stabilize
- Capture multiple frames and compare
- Check for rapid lighting changes
- Verify both cheeks are visible

### Processing Errors
- Check `processingStatus` value
- Review warnings list
- If "fallbackUsed": ML model unavailable, using heuristic
- If "failed": No face detected in frame

---

## Reporting Issues

When reporting issues, capture and include:
1. Screenshot of the full debug sheet (all 4 tabs)
2. Environment description (lighting, background, distance)
3. Device model and iOS version
4. Reproducibility steps

The debug frame can be saved to Photos using the "Save Frame to Photos" button for manual inspection.
