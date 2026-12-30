"""Draw the areas of interest on the stimuli, to check them. See README.md for how to make areas of interest."""
from load_recording import analysis_folder
from titta.analysis import COLORS, draw_aois, load_aois, load_image, save_image

THRESHOLD = .8      # brighter pixels are inside an area, from 0 (black) to 1 (white). Use the same value in d_AOIfix.py

INDIVIDUAL = False  # also save an image of each area by itself

folder = analysis_folder()
out = folder / 'results/AOImasks'
out.mkdir(parents=True, exist_ok=True)

for aoi_folder in sorted(f for f in (folder / 'AOIs').glob('*') if f.is_dir()):
    file = folder / 'stimuli' / aoi_folder.name
    if not file.is_file():
        print(f'{aoi_folder.name}: there is no such image in {file.parent}')
        continue
    aois = load_aois(aoi_folder, THRESHOLD)
    print(f"{aoi_folder.name}: {', '.join(aois)}")
    image = load_image(file)
    save_image(out / aoi_folder.name, draw_aois(image, aois))
    if INDIVIDUAL:
        (out / f'{aoi_folder.name}_AOIs').mkdir(exist_ok=True)
        for k, (name, mask) in enumerate(aois.items()):
            save_image(out / f'{aoi_folder.name}_AOIs' / f'{name}.png', draw_aois(image, {name: mask}, COLORS[k % len(COLORS):]))
