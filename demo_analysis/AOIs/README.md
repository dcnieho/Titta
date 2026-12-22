# Mapping fixations to areas of interest

Create a folder under `demo_analysis/AOIs` for each stimulus. Include the stimulus extension in the folder name. Each mask is a PNG named after one AOI. For example, the mask for the first rabbit's eye is [konijntjes1024x768.jpg/eye_rabbit1.png](konijntjes1024x768.jpg/eye_rabbit1.png).

- Use the original stimulus dimensions and orientation. The analysis uses the recorded presentation rectangle to handle on-screen scaling and positioning.
- Paint the AOI white on a black background. Flatten transparency. For colour images the loader uses the red channel and ignores alpha.
- In both `d_drawAOIs.m` and `d_AOIfix.m`, set `maskThreshold` to a value from 0 inclusive to 1 exclusive. The default includes intensities strictly above 0.8 after scaling to [0, 1]. Logical masks are used directly.
- Masks may overlap. Each hit produces its own row, so count unique fixations when estimating total fixation time across overlapping AOIs.

Put stimulus images in `demo_analysis/stimuli`. Run `d_drawAOIs.m` to inspect the overlays in `results/AOImasks`. After running `a_ophakker.m` and `b_detFix.m`, run `d_AOIfix.m` to assign fixations that start after stimulus onset. The assignment uses the fixation centre and includes the top and left edges of a rectangle while excluding the right and bottom edges.

| AOI number | Meaning |
| --- | --- |
| Positive | Hit on the named mask |
| 0 | On the stimulus outside all masks, including stimuli without masks |
| -1 | On screen outside the stimulus |
| -2 | Outside the screen |
