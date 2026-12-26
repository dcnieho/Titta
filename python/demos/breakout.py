"""Breakout: move the paddle by looking left and right, and hit all blocks with the ball. Escape stops the game."""
import numpy as np
from psychopy import event, visual

from titta import Titta, gaze_pixels, get_eyes_to_use
from titta.calibration import AnimatedDisplay

DUMMY = False                   # True: use the mouse instead of an eye tracker. There is then no calibration
REFRESH_RATE = 60               # of the screen, in Hz. This is checked
BLOCKS_PER_ROW, ROWS = 15, 3
POINTS_PER_BLOCK = 5
PADDLE_SLOPE = 10               # of the ends of the paddle, in degrees. The ball bounces off to the side there
MAX_START_ANGLE = 30            # degrees from vertical
ACCELERATION = .015             # how much faster the ball gets per second, as a fraction of its speed


class Ball:
    """A ball that bounces off straight edges. Positions are in pixels, with y upward."""

    def __init__(self, position, velocity, radius):
        self.position = np.array(position, float)
        self.velocity = np.array(velocity, float)
        self.radius = radius

    def move(self, duration, edges):
        """Move for ``duration`` seconds. ``edges`` have a shape of n x 2 points x 2 coordinates.

        Returns the indices of the edges that it hit.
        """
        hits = []
        self.velocity *= 1 + ACCELERATION * duration
        while duration > 0 and len(hits) < 20:
            times, normals = self._time_to_hit(edges)
            first = np.argmin(times)
            if times[first] > duration:
                break
            self.position += self.velocity * times[first]
            duration -= times[first]
            self.velocity -= 2 * (self.velocity @ normals[first]) * normals[first]
            hits.append(first)
        self.position += self.velocity * duration
        return hits

    def _time_to_hit(self, edges):
        """When the ball would touch each edge, and the direction from there to the center of the ball."""
        start, along = edges[:, 0], edges[:, 1] - edges[:, 0]
        length = np.linalg.norm(along, axis=1)
        normal = np.column_stack([-along[:, 1], along[:, 0]]) / length[:, None]
        distance = np.sum((self.position - start) * normal, axis=1)
        normal *= np.where(distance < 0, -1, 1)[:, None]        # toward the ball
        times, normals = np.full(len(edges), np.inf), normal.copy()
        with np.errstate(divide='ignore', invalid='ignore'):
            # The straight part. Only when moving toward it, otherwise the ball has just bounced off
            speed = -normal @ self.velocity
            t = np.maximum((np.abs(distance) - self.radius) / speed, 0)
            touch = self.position + t[:, None] * self.velocity - start
            where = np.sum(touch * along, axis=1) / length ** 2
            hit = (speed > 0) & (where >= 0) & (where <= 1)
            times[hit] = t[hit]
            # The ends
            for end in edges[:, 0], edges[:, 1]:
                offset = self.position - end
                a, b = self.velocity @ self.velocity, offset @ self.velocity
                c = np.sum(offset ** 2, axis=1) - self.radius ** 2
                t = np.maximum((-b - np.sqrt(b ** 2 - a * c)) / a, 0)
                hit = (b < 0) & (t < times)     # false if t is NaN: it does not touch
                times[hit] = t[hit]
                touch = offset[hit] + t[hit, None] * self.velocity
                normals[hit] = touch / np.linalg.norm(touch, axis=1)[:, None]
        return times, normals


def get_edges(corners):
    """The edges of a shape."""
    return np.stack([corners, np.roll(corners, -1, axis=0)], axis=1)


settings = Titta.get_defaults('Tobii Pro Spectrum')
settings.cal.draw_function = AnimatedDisplay()
settings.ui.button.val.continue_.string = 'start game (<i>spacebar<i>)'
tracker = Titta(settings, dummy=DUMMY)
tracker.init()

win = visual.Window(fullscr=True, units='pix', color='gray', multiSample=True, numSamples=4, infoMsg='')
frame_rate = 1 / win.monitorFramePeriod
if abs(frame_rate - REFRESH_RATE) > .05 * REFRESH_RATE:
    raise RuntimeError(f'Expected a refresh rate of {REFRESH_RATE} Hz, but got {frame_rate:.1f} Hz.')
frame_time = 1 / frame_rate
tracker.calibrate(win)

# Make the world
width, height = win.size
right, top = width / 2, height / 2
walls = get_edges(np.array([(-right, -top), (right, -top), (right, top), (-right, top)]))       # the first is the bottom
block_width, block_height = width / BLOCKS_PER_ROW, height / 20
blocks = [visual.Rect(win, block_width - 2, block_height - 2, lineWidth=2, colorSpace='rgb255', fillColor=(112, 146, 190),
                      lineColor=(81, 121, 176), pos=(-right + (column + .5) * block_width, top - height / 10 - (row + .5) * block_height))
          for row in range(ROWS) for column in range(BLOCKS_PER_ROW)]
block_corners = np.array([(-1, -1), (1, -1), (1, 1), (-1, 1)]) * (block_width, block_height) / 2

# The top of the paddle is highest in the middle
paddle_width, paddle_height, paddle_bottom = width / 10, height / 40, -top + height / 100
x = np.linspace(-paddle_width / 2, paddle_width / 2, 41)
slope = np.tan(np.radians(PADDLE_SLOPE))
y = paddle_bottom + paddle_height + slope * (paddle_width / 4 - x ** 2 / paddle_width)
paddle_corners = np.array([*zip(x, y), (x[-1], paddle_bottom), (x[0], paddle_bottom)])
paddle = visual.ShapeStim(win, vertices=paddle_corners, fillColor=(208, 0, 0), lineColor=None, colorSpace='rgb255')

angle = np.radians(np.random.uniform(-MAX_START_ANGLE, MAX_START_ANGLE))
ball = Ball((0, y.max() + height / 15), height / 2 * np.array([np.sin(angle), np.cos(angle)]), height / 60)
ball_stimulus = visual.Circle(win, ball.radius, fillColor='white', lineColor=None)

# Play
eyes = get_eyes_to_use(tracker)
tracker.buffer.start('gaze')
paddle_x = 0
lost = False
while blocks and not lost and not event.getKeys(['escape']):
    for block in blocks:
        block.draw()
    paddle.pos = paddle_x, 0
    paddle.draw()
    ball_stimulus.pos = ball.position
    ball_stimulus.draw()
    win.flip()

    # Move the ball, with the paddle as it is on the screen now
    edges = np.concatenate([walls, get_edges(paddle_corners + (paddle_x, 0)), *(get_edges(block_corners + b.pos) for b in blocks)])
    first_block = len(edges) - 4 * len(blocks)
    hits = ball.move(frame_time, edges)
    lost = 0 in hits
    hit_blocks = {(hit - first_block) // 4 for hit in hits if hit >= first_block}
    blocks = [block for k, block in enumerate(blocks) if k not in hit_blocks]

    # Move the paddle to where the participant looks: the last valid gaze, of one or both eyes
    gaze, _, _ = gaze_pixels(tracker.buffer.consume_n('gaze'), win.size, eyes, 'latest')
    if np.isfinite(gaze[0]):
        paddle_x = np.clip(gaze[0] - width / 2, -right + paddle_width / 2, right - paddle_width / 2)
        # If it is now where the ball is, put the ball on top of it
        if abs(ball.position[0] - paddle_x) < paddle_width / 2 + ball.radius:
            surface = np.interp(ball.position[0] - paddle_x, x, y) + 1.02 * ball.radius
            if ball.position[1] < surface:
                ball.position[1] = surface
                ball.velocity[1] = abs(ball.velocity[1])

tracker.buffer.stop('gaze')
points = (ROWS * BLOCKS_PER_ROW - len(blocks)) * POINTS_PER_BLOCK
result = 'You won!' if not blocks else 'Game over'
message = visual.TextStim(win, f'{result}\n{points} points', color='black', height=height / 25)
for _ in range(round(3 / frame_time)):
    message.draw()
    win.flip()

tracker.deinit()
win.close()
