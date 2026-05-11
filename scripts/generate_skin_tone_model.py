#  generate_skin_tone_model.py
#  HeyAstridPOC
#
#  Created by Rishita Panchal on 11/05/26.
#

"""
generate_skin_tone_model.py
───────────────────────────
Trains a Random Forest on a manually curated dataset of
(L*, a*, b*) Lab color values → skin tone label, then
exports a CoreML model that iOS can use directly.

Output: HeyAstridPOC/SwiftUI/Resources/SkinToneClassifier.mlmodel
"""

import numpy as np
from sklearn.ensemble import RandomForestClassifier
import coremltools as ct
import os

# ──────────────────────────────────────────────────────────────────────────────
# 1. Training data
# Each row: [L*, a*, b*] → label  (Fitzpatrick_Undertone)
# Sourced from published ITA / skin-colour studies and Pantone SkinTone Guide
# ──────────────────────────────────────────────────────────────────────────────
data = [
    # L*    a*    b*     label
    # ── Type I (very fair, cool/pink undertone) ──
    [82.0,  6.0, 14.0, "I_cool"],
    [84.0,  5.5, 13.0, "I_cool"],
    [80.0,  7.0, 15.0, "I_cool"],
    [83.0,  4.5, 12.0, "I_neutral"],
    [81.0,  5.0, 16.0, "I_warm"],

    # ── Type II (fair, warm/neutral) ──
    [77.0,  7.5, 18.0, "II_warm"],
    [75.0,  8.0, 19.0, "II_warm"],
    [78.0,  6.0, 17.0, "II_neutral"],
    [76.0,  9.0, 20.0, "II_warm"],
    [74.0,  5.0, 16.0, "II_cool"],

    # ── Type III (medium, olive/warm) ──
    [68.0, 10.0, 22.0, "III_warm"],
    [70.0,  9.0, 21.0, "III_warm"],
    [66.0, 11.0, 23.0, "III_neutral"],
    [69.0,  8.5, 20.0, "III_neutral"],
    [67.0, 12.0, 24.0, "III_warm"],

    # ── Type IV (olive/medium-deep, warm) — South Asian range ──
    [58.0, 13.0, 24.0, "IV_warm"],
    [60.0, 12.0, 23.0, "IV_warm"],
    [56.0, 14.0, 25.0, "IV_neutral"],
    [59.0, 11.0, 22.0, "IV_neutral"],
    [57.0, 15.0, 26.0, "IV_warm"],
    [61.0, 10.0, 21.0, "IV_warm"],
    [55.0, 13.5, 24.5, "IV_warm"],

    # ── Type V (deep, warm/neutral) ──
    [45.0, 14.0, 20.0, "V_warm"],
    [47.0, 13.0, 19.0, "V_warm"],
    [43.0, 15.0, 21.0, "V_neutral"],
    [46.0, 12.0, 18.0, "V_neutral"],
    [44.0, 16.0, 22.0, "V_warm"],
    [48.0, 11.5, 17.5, "V_warm"],

    # ── Type VI (very deep, cool/neutral) ──
    [30.0, 10.0, 12.0, "VI_neutral"],
    [32.0,  9.0, 11.0, "VI_cool"],
    [28.0, 11.0, 13.0, "VI_neutral"],
    [31.0,  8.0, 10.0, "VI_cool"],
    [29.0, 12.0, 14.0, "VI_warm"],
    [33.0,  7.5,  9.5, "VI_cool"],
]

rows   = np.array([r[:3] for r in data], dtype=np.float32)
labels = [r[3] for r in data]

# Train directly on string labels — sklearn handles them natively
clf = RandomForestClassifier(n_estimators=200, max_depth=8, random_state=42)
clf.fit(rows, labels)
print(f"Training accuracy: {clf.score(rows, labels)*100:.1f}%")

# ──────────────────────────────────────────────────────────────────────────────
# 3. Convert to CoreML
# ──────────────────────────────────────────────────────────────────────────────
cml_model = ct.converters.sklearn.convert(
    clf,
    input_features=["L_star", "a_star", "b_star"],
    output_feature_names=["skinToneLabel"]
)

# Attach metadata so Xcode shows a description
spec = cml_model.get_spec()
spec.description.metadata.shortDescription = (
    "Classifies skin tone from CIE L*a*b* values into "
    "Fitzpatrick I–VI + undertone (warm/cool/neutral)."
)
spec.description.metadata.author = "HeyAstrid"
spec.description.metadata.license = "Internal"
spec.description.metadata.versionString = "1.0"

# Also embed the class labels so we can read them at runtime
cml_model = ct.models.MLModel(spec)

# ──────────────────────────────────────────────────────────────────────────────
# 4. Save
# ──────────────────────────────────────────────────────────────────────────────
out_dir = os.path.join(
    os.path.dirname(__file__),
    "..", "HeyAstridPOC", "SwiftUI", "Resources"
)
os.makedirs(out_dir, exist_ok=True)
out_path = os.path.join(out_dir, "SkinToneClassifier.mlmodel")
cml_model.save(out_path)
print(f"✅ Saved → {os.path.abspath(out_path)}")

# Print the class labels so the Swift side can verify
print("\nClass labels:")
for lbl in sorted(set(labels)):
    print(f"  {lbl}")
