# Human character development — V0.13

This branch is a model laboratory only. The published V0.12.7 world stays unchanged.

## Baseline A (first prototype, not approved)
Six metric meshes: male and female, child/adult/elder. Use modest, practical hide clothing, normal human proportions, age-specific silhouettes, simple volumetric hair, earthy materials and readable silhouettes at settlement-game camera distances. Dawn of Man is a visual direction, not an asset source. Do not redistribute its assets.

The initial procedural geometry is only a blockout: the facial sculpt, hands, clothing folds, hair shape and joins require visual inspection. No skinning, animation rig or playable human behavior is included. Export each model to GLB and capture front, oblique, side and back views. Triangle counts are diagnostics, not artificial release limits.

## Three subsequent comparison versions
The owner will give distinct design requirements after the baseline preview. Keep each alternative independently named and versioned, with the same six character categories and comparable camera framing, and preserve preceding alternatives. Do not choose or merge the final style until the owner approves it. No official release is authorized by this preview.

## Owner-approved natural art direction — 2026-12-16
The owner approved the latest male/female three-age concept sheets with ordinary, natural body proportions. Avoid heroic muscles, exaggerated body lines and cartoon faces. Use practical asymmetrical hide garments with muted brown/grey fur, cord belts and simple accessories. Children remain proportionally smaller and modestly clothed; elders have subtle forward posture and grey hair. Preserve the previous A mesh source. The new independent implementation is src/people/human_model_natural.gd. Concept approval is not final mesh approval. Compare actual four-angle, adult facial close-up, and strategy-camera captures; verify all six GLB round trips. Do not publish or add characters to the gameplay map until the owner reviews the real models. Earlier three-variant comparison requirement is retained if the owner requests further variants.
