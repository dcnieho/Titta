"""Cut recordings into trials, and save the gaze and messages of each trial as text files.

This is for analyses in other programs. The other scripts in this folder do not need these files. Also copies the
stimuli to the folder stimuli, if they are still where they were during the experiment.
"""
import shutil

from load_recording import analysis_folder, load_trials
from titta.analysis import stimulus_file

folder = analysis_folder()
samples_folder = folder / 'data/samples_ophak'
messages_folder = folder / 'data/msgs_ophak'
stimuli_folder = folder / 'stimuli'
for f in (samples_folder, messages_folder, stimuli_folder):
    f.mkdir(parents=True, exist_ok=True)

COLUMNS = {'system_time_stamp': 't', 'left_x': 'gaze_point_LX', 'left_y': 'gaze_point_LY', 'right_x': 'gaze_point_RX',
           'right_y': 'gaze_point_RY', 'left_pupil': 'pupil_diameter_L', 'right_pupil': 'pupil_diameter_R'}

for trial in load_trials(folder):
    print(trial.id)
    samples = trial.samples[list(COLUMNS)].rename(columns=COLUMNS)
    samples = samples.round({name: 4 if 'pupil' in name else 2 for name in samples})
    samples.to_csv(samples_folder / f'{trial.id}.txt', sep='\t', index=False, na_rep='NaN')
    text = ''.join(f'{time}\t{message}\n' for time, message in trial.messages)
    (messages_folder / f'{trial.id}.txt').write_text(text, encoding='utf-8')

    if not (stimuli_folder / trial.name).exists():
        try:
            shutil.copy(stimulus_file(trial), stimuli_folder / trial.name)
        except FileNotFoundError:
            print(f'  Put the image {trial.name} in {stimuli_folder} yourself, it was not found')
