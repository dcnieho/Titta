"""Drawing on images, which are NumPy arrays (height by width by 3, uint8), and writing videos."""
from functools import lru_cache
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont


def load_image(file):
    """Read an image file as a color image."""
    with Image.open(file) as image:
        if image.mode.startswith('I'):      # 16 bits. Pillow does not scale these itself
            image = Image.fromarray(np.rint(np.asarray(image) / 257).astype(np.uint8))
        return np.array(image.convert('RGB'))


def save_image(file, image):
    """Save an image. The extension of the file name determines the format."""
    Image.fromarray(image).save(file)


def resize_image(image, size):
    """Resize to (width, height)."""
    return np.array(Image.fromarray(image).resize(tuple(size)))


def draw_dot(image, position, radius, color, opacity=1):
    """Draw a dot on an image. The top left of the image is (0, 0)."""
    _draw(image, position, position, radius, color, opacity)


def draw_line(image, start, end, radius, color, opacity=1):
    """Draw a line on an image. ``radius`` is half its width."""
    _draw(image, start, end, radius, color, opacity)


def _draw(image, start, end, radius, color, opacity):
    start, end = np.asarray(start, float), np.asarray(end, float)
    if not np.isfinite([start, end]).all():
        return
    low = np.maximum(np.floor(np.minimum(start, end) - radius), 0).astype(int)
    high = np.minimum(np.ceil(np.maximum(start, end) + radius), image.shape[1::-1]).astype(int)
    if (low >= high).any():
        return
    # Distance of the center of each pixel to the line
    dx = np.arange(low[0], high[0]) + .5 - start[0]
    dy = np.arange(low[1], high[1])[:, None] + .5 - start[1]
    line = end - start
    if line.any():
        t = np.clip((dx * line[0] + dy * line[1]) / (line ** 2).sum(), 0, 1)
        dx, dy = dx - t * line[0], dy - t * line[1]
    alpha = opacity * np.clip(radius + .5 - np.hypot(dx, dy), 0, 1)[..., None]
    part = image[low[1]:high[1], low[0]:high[0]]
    part[:] = np.rint(part * (1 - alpha) + np.asarray(color, float) * alpha)


def draw_label(image, text, position=(6, 6)):
    """Write white text on black. ``position`` is that of its top left corner."""
    label = _label(text, max(12, round(image.shape[1] / 50)))
    x, y = (int(round(p)) for p in position)
    x0, y0 = max(x, 0), max(y, 0)
    part = image[y0:max(y + label.shape[0], 0), x0:max(x + label.shape[1], 0)]
    part[:] = label[y0 - y:, x0 - x:][:part.shape[0], :part.shape[1], None]


@lru_cache(256)
def _label(text, size):
    font = ImageFont.load_default(size)
    left, top, right, bottom = font.getbbox(text)
    # The same height for each text
    _, top, _, bottom = font.getbbox('0123456789')
    pad = max(2, size // 6)
    image = Image.new('L', (int(right - left) + 2 * pad, int(bottom - top) + 2 * pad))
    ImageDraw.Draw(image).text((pad - left, pad - top), text, 255, font)
    return np.array(image)


def write_video(file, fps, frames):
    """Write images to an MP4 file (H.264). ``frames`` can be a generator, so that not all need to be in memory."""
    import imageio_ffmpeg
    writer = None
    try:
        for frame in frames:
            # This format needs an even width and height
            frame = np.pad(frame, ((0, frame.shape[0] % 2), (0, frame.shape[1] % 2), (0, 0)), 'edge')
            if writer is None:
                writer = imageio_ffmpeg.write_frames(str(Path(file)), frame.shape[1::-1], fps=fps, macro_block_size=1,
                                                     ffmpeg_log_level='error')
                writer.send(None)
            writer.send(np.ascontiguousarray(frame))
    finally:
        if writer is not None:
            writer.close()


def trial_image(trial, folder=None, aois=None):
    """The stimulus of a trial, and the scale from pixels on the screen to pixels of this image.

    The image is taken from ``folder`` if it is there, or else from where it was during the
    experiment. The outlines of ``aois`` (see :func:`titta.analysis.load_aois`) are drawn if given.
    """
    image = load_image(stimulus_file(trial, folder))
    left, top, right, bottom = trial.rect
    scale = np.array(image.shape[1::-1]) / (right - left, bottom - top)
    for mask in (aois or {}).values():
        from .aois import outline
        if mask.shape != image.shape[:2]:
            raise ValueError(f'The areas of interest and the image of {trial.name} differ in size.')
        image[outline(mask)] = 0, 255, 255
    return image, scale


def stimulus_file(trial, folder=None):
    """The file with the stimulus of a trial."""
    files = [] if folder is None else [Path(folder) / trial.name]
    if trial.stimulus is not None and 'folder' in trial.stimulus.f_info:
        files.append(Path(trial.stimulus.f_info.folder) / trial.name)
    for file in files:
        if file.is_file():
            return file
    raise FileNotFoundError(f"Cannot find the image {trial.name}. Looked for: {', '.join(map(str, files))}")


def gaze_video(trial, image, scale=1, fps=60, speed=1, timecode=True, separate_eyes=True, trail=0,
               show_fixations=True, grow_fixations=True, include_baseline=False):
    """Yield the frames of a video of the gaze during a trial, for :func:`write_video`.

    ``image`` and ``scale`` are those of :func:`trial_image`. ``speed`` below 1 is slow motion, ``trail``
    is how long the path of the gaze stays visible, in ms. Fixations are circles that grow with time.
    """
    def to_image(xy):
        return (np.asarray(xy, float) - trial.rect[:2]) * scale

    s = trial.samples if include_baseline else trial.samples[trial.samples.time >= 0]
    time = s.time.to_numpy()
    if separate_eyes:
        paths = [(s[['left_x', 'left_y']], (255, 40, 40)), (s[['right_x', 'right_y']], (40, 120, 255))]
    else:
        from .trials import average_eyes
        paths = [(average_eyes(s), (255, 40, 40))]
    paths = [(to_image(xy), color) for xy, color in paths]
    fixations = trial.fixations if show_fixations else None
    gap = 1.5e3 / trial.frequency       # ms. Samples further apart are not connected

    first = trial.baseline if include_baseline else 0
    for now in np.arange(first, trial.duration, 1000 * speed / fps):
        frame = image.copy()
        if now < 0:
            frame[:] = 127
            draw_dot(frame, to_image(np.array(trial.resolution) / 2), 6, (0, 0, 0))
        k = np.searchsorted(time, now, 'right') - 1     # the last sample
        if k >= 0 and now - time[k] <= gap:
            for xy, color in paths:
                for j in range(k, 0, -1):
                    if now - time[j - 1] > trail or time[j] - time[j - 1] > gap:
                        break
                    draw_line(frame, xy[j - 1], xy[j], 2, color, .6)
                draw_dot(frame, xy[k], 10, color, .8)
        if fixations is not None:
            # Ends at FixStart + FixDur, which is one sample after FixEnd
            current = fixations[(fixations.FixStart <= now) & (now < fixations.FixStart + fixations.FixDur)]
            for fix in current.itertuples():
                radius = 12 + (np.sqrt(now - fix.FixStart) if grow_fixations else 0)
                draw_dot(frame, to_image((fix.XPos, fix.YPos)), radius, (0, 255, 60), .45)
        if timecode:
            draw_label(frame, f'{now / 1000:.2f} s')
        yield frame
