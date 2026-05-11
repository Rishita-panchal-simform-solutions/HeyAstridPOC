#  build_model.py
#  HeyAstridPOC
#
#  Created by Rishita Panchal on 11/05/26.
#

"""
Builds SkinToneClassifier.mlmodel directly via CoreML protobuf spec.
No NeuralNetworkBuilder, no sklearn — maximum compatibility.

Input:  L_star, a_star, b_star  (MultiArray, shape [1])
Output: skinToneLabel (String), classScores (Dictionary<String,Double>)
"""
import os
import numpy as np
import coremltools as ct
from coremltools.proto import Model_pb2, FeatureTypes_pb2

CLASSES = [
    "I_cool","I_neutral","I_warm",
    "II_cool","II_neutral","II_warm",
    "III_neutral","III_warm",
    "IV_neutral","IV_warm",
    "V_neutral","V_warm",
    "VI_cool","VI_neutral","VI_warm",
]

CENTROIDS = np.array([
    [81.5, 5.8,13.5],[83.0, 4.5,12.0],[81.0, 5.0,16.0],
    [74.0, 5.0,16.0],[78.0, 6.0,17.0],[76.5, 8.5,19.5],
    [67.0,11.0,23.0],[68.5,10.5,22.5],
    [57.5,12.5,23.5],[58.5,12.5,24.0],
    [45.5,13.5,19.5],[46.5,13.0,20.0],
    [30.5, 8.5,10.5],[30.0,10.0,12.0],[29.0,12.0,14.0],
], dtype=np.float64)

n = len(CLASSES)

# ── Build spec manually ───────────────────────────────────────────────────────
spec = Model_pb2.Model()
spec.specificationVersion = 4

# ── Inputs ────────────────────────────────────────────────────────────────────
for name in ["L_star", "a_star", "b_star"]:
    inp = spec.description.input.add()
    inp.name = name
    inp.type.multiArrayType.shape.append(1)
    inp.type.multiArrayType.dataType = FeatureTypes_pb2.ArrayFeatureType.DOUBLE

# ── Outputs ───────────────────────────────────────────────────────────────────
out_label = spec.description.output.add()
out_label.name = "skinToneLabel"
out_label.type.stringType.SetInParent()

out_probs = spec.description.output.add()
out_probs.name = "classScores"
out_probs.type.dictionaryType.stringKeyType.SetInParent()

spec.description.predictedFeatureName       = "skinToneLabel"
spec.description.predictedProbabilitiesName = "classScores"

# ── NeuralNetworkClassifier ───────────────────────────────────────────────────
nn = spec.neuralNetworkClassifier

# Class labels
for lbl in CLASSES:
    nn.stringClassLabels.vector.append(lbl)

nn.labelProbabilityLayerName = "softmax_out"

# Layer 1: Concatenate 3 inputs (each [1]) → [3]
concat = nn.layers.add()
concat.name = "concat"
concat.input.extend(["L_star", "a_star", "b_star"])
concat.output.append("vec3")
concat.concat.sequenceConcat = False

# Layer 2: InnerProduct (fully-connected): 3 → n
#   W[i,j] = centroid[i][j],  bias[i] = -0.5 * ||centroid[i]||^2
fc = nn.layers.add()
fc.name = "nearest_centroid"
fc.input.append("vec3")
fc.output.append("fc_out")

W_flat = CENTROIDS.astype(np.float32).flatten()   # shape (n*3,) row-major
bias   = (-0.5 * np.sum(CENTROIDS**2, axis=1)).astype(np.float32)

fc.innerProduct.inputChannels  = 3
fc.innerProduct.outputChannels = n
fc.innerProduct.hasBias        = True
fc.innerProduct.weights.floatValue.extend(W_flat.tolist())
fc.innerProduct.bias.floatValue.extend(bias.tolist())

# Layer 3: Softmax → class probabilities
sm = nn.layers.add()
sm.name = "softmax"
sm.input.append("fc_out")
sm.output.append("softmax_out")
sm.softmax.SetInParent()

# ── Metadata ──────────────────────────────────────────────────────────────────
spec.description.metadata.shortDescription = (
    "Nearest-centroid skin-tone classifier. Lab -> Fitzpatrick+undertone."
)
spec.description.metadata.author = "HeyAstrid"
spec.description.metadata.versionString = "1.0"

# ── Save ──────────────────────────────────────────────────────────────────────
out_dir = os.path.join(
    os.path.dirname(os.path.abspath(__file__)),
    "..", "HeyAstridPOC", "SwiftUI", "Resources")
os.makedirs(out_dir, exist_ok=True)
out_path = os.path.join(out_dir, "SkinToneClassifier.mlmodel")

model = ct.models.MLModel(spec)
model.save(out_path)
print("Saved ->", os.path.abspath(out_path))

# ── Sanity check ──────────────────────────────────────────────────────────────
m = ct.models.MLModel(out_path)

def predict(L, a, b):
    inp = {
        "L_star": np.array([L], dtype=np.float64),
        "a_star": np.array([a], dtype=np.float64),
        "b_star": np.array([b], dtype=np.float64),
    }
    return m.predict(inp)["skinToneLabel"]

print(f"L*=58 a*=13 b*=24  -> {predict(58,13,24)}  (expected IV_warm)")
print(f"L*=30 a*=9  b*=11  -> {predict(30, 9,11)}  (expected VI_neutral)")
print(f"L*=81 a*=6  b*=14  -> {predict(81, 6,14)}  (expected I_cool)")
print("\nCLASSES =", CLASSES)
