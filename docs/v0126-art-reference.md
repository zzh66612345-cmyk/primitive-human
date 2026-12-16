# V0.12.6 art reference and acceptance

## Visual references (reference only, not redistributable game assets)
- Madruga Works official site: https://dawnofman.madrugaworks.com/
- Official Steam gallery and trailers: https://store.steampowered.com/app/858810/Dawn_of_Man/
- Official winter screenshot: https://shared.akamai.steamstatic.com/store_item_assets/steam/apps/858810/ss_76c9623ef49699be812227e35237106fee6ffece.1920x1080.jpg?t=1726048664
- Official winter update image: https://clan.fastly.steamstatic.com/images/32831408/5acfd64edd480717f6afff37b8df23354b083605.png
- Gameplay reference: https://www.youtube.com/watch?v=2DWdvVWiRpo (video identified; complete video review pending).

Observed in reference screenshots: snow is mixed with exposed grass/earth and rocks; evergreen crowns remain present in winter; trees have varied heights and spacing; rock slopes display distinct surface detail rather than smooth monochrome relief. Animal silhouettes and terrain scale should read naturally. Do not copy Dawn of Man proprietary assets.

## Candidate lawful resources (not yet imported)
- https://polyhaven.com/a/pine_tree_01 (CC0; source geometry is too heavy for direct mobile use)
- https://polyhaven.com/a/fir_tree_01 (CC0; needs simplification and texture baking)
- https://polyhaven.com/a/rock_face_01 (CC0)
- https://polyhaven.com/a/rock_moss_set_01 (CC0)
- https://docs.ambientcg.com/license/ (CC0 materials)
- https://opengameart.org/content/cc0-3d-animals-creatures (individual asset license and mesh quality must be checked)
- https://mint.gg/free-3d-models/collection/forest-and-woodland-animals/realistic (candidate animals; verify individual provenance, license, topology and animation suitability before import)

## Acceptance
Preserve 4 x 4 km world, wet shores, signed differential updates, thermal policy. Owner revised the performance standard: no fixed 500,000 scene-triangle or 300 draw-call release ceiling, and no forced 64-face distant tree gate. Record geometry, draw calls and frame timings for diagnostics; prioritize actual Android frame pacing, sustained smoothness and thermal behavior. Keep LOD, streaming and thermal protection; do not claim software measurements are device results. No asset size cap. Continuous annual snow and vegetation transitions; winter retain evergreen foliage and patchy exposed terrain; independent species silhouettes and metric proportions; natural woodland density; textured rocky slopes. Capture actual near, overhead and distant views, all four seasons plus transition boundaries, and every species. Do not treat software render tests as physical device thermal tests. No publication until regression tests and actual visual evidence reviewed.
