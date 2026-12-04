# Third-Party Licenses & Anatomical Model Attributions

Stethoscore incorporates rendered 3D anatomical assets derived from open-access, commercially usable medical reference meshes published by the **NIH HuBMAP Consortium — Human Reference Atlas (HRA)** under the **Creative Commons Attribution 4.0 International (CC BY 4.0)** license.

The [artwork reference catalogue](Design/Artwork/REFERENCES.md) lists the source images and models for the full collection and its animations.

## NIH HuBMAP Human Reference Atlas (CCF 3D Reference Object Library)

- **Creator / Copyright**: HuBMAP Consortium (Cyberinfrastructure for Network Science Center, Indiana University; National Institutes of Health Common Fund HuBMAP Program), incorporating data from the **National Library of Medicine Visible Human Project** and the **Allen Institute for Brain Science (Allen Human Reference Atlas — 3D, 2020)**.
- **Source Repository**: https://github.com/hubmapconsortium/ccf-releases and https://github.com/hubmapconsortium/ccf-3d-reference-object-library
- **License**: Creative Commons Attribution 4.0 International (CC BY 4.0) — https://creativecommons.org/licenses/by/4.0/
- **Commercial Use**: Permitted under CC BY 4.0 with attribution.

### Models Used & Modifications Made

1. **Human Heart (`StudyArt-heart3d.imageset`)**
   - **Source Mesh**: [`VH_M_Heart_v1.0.glb`](https://github.com/hubmapconsortium/ccf-3d-reference-object-library/blob/f1a3a63f110e27ff0736047d52d04dba5d3087f9/VH_Male/v1.0/VH_M_Heart_v1.0.glb) (Visible Human Male Heart v1.0, HuBMAP CCF 3D Reference Object Library).
   - **Modifications**: Filtered distal aortic, neck-vessel and inferior vena cava segments to frame the heart, aortic arch, proximal great vessels, and coronary vasculature; re-shaded and raytraced with custom studio lighting, physically based materials, and contact shadow framing for mobile UI display.

2. **Human Brain (`StudyArt-brain3d.imageset`)**
   - **Source Mesh**: [`3d-vh-m-allen-brain.glb`](https://github.com/hubmapconsortium/ccf-releases/blob/b036a91aaf7234f462b1249d4a5f4fb0e982f412/v2.0/models/3d-vh-m-allen-brain.glb) (Allen Human Reference Atlas Brain v2.0, HuBMAP CCF 3D Reference Object Library, licensed CC BY 4.0 as of v2.0).
   - **Modifications**: Excluded peripheral optic chiasm sub-mesh to isolate the cerebral cortex, cerebellum, and brainstem; re-shaded and raytraced with custom studio lighting, physically based materials, and contact shadow framing for mobile UI display.

3. **Human Lungs & Lower/Upper Respiratory Tract (`StudyArt-anatomy3d.imageset`)**
   - **Source Meshes**: [v1.4 source collection](https://github.com/hubmapconsortium/ccf-3d-reference-object-library/tree/f1a3a63f110e27ff0736047d52d04dba5d3087f9/VH_Male/v1.4), specifically `3d-vh-m-lung.glb`, `3d-vh-m-trachea.glb`, `3d-vh-m-main-bronchus.glb`, and `3d-vh-m-larynx.glb` (Visible Human Male Respiratory System, HuBMAP CCF 3D Reference Object Library).
   - **Modifications**: Combined in shared HRA anatomical coordinates; re-shaded and raytraced with custom studio lighting, physically based materials, and contact shadow framing for mobile UI display.


For local renders, download these six GLB files to a directory, name them `heart.glb`, `brain.glb`, `lung.glb`, `trachea.glb`, `main-bronchus.glb`, and `larynx.glb`, then point `STETHO_HRA_MODELS` at that directory. The app bundles the renders. The renderer positions the three reference subjects on matching display bases and uses separate resin shades for visible structures.
