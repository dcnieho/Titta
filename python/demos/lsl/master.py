"""Networked experiment: run this on the computer of the operator, and client.py on those of the participants.

See README.md in this folder.
"""
import json
import math
import time

import pylsl
from communication import check_wait, is_pressed, make_outlet, wait_for, warm_up

TIMEOUT = 300       # seconds, for each time that this waits

outlet = make_outlet('Wally_master', 'Wally_finder_master')

print('Connecting to clients... Press q to start with those that are connected')
clients = {}        # name of the computer, and the stream with its messages
start = time.monotonic()
while not (clients and is_pressed('q')):
    check_wait(start, TIMEOUT, 'clients')
    for info in pylsl.resolve_byprop('type', 'Wally_client', 0, .1):
        if info.hostname() not in clients:
            clients[info.hostname()] = pylsl.StreamInlet(info)
            print(f'Client connected: {info.hostname()} ({info.source_id()}). Connected clients: {", ".join(sorted(clients))}')
    time.sleep(.1)
for inlet in clients.values():
    warm_up(outlet, inlet, TIMEOUT)

outlet.push_sample(['get_eye_tracker'])
trackers = wait_for('eye_tracker', clients, TIMEOUT)
for name, tracker in trackers.items():
    print('{} ({} @ {})'.format(name, *tracker.split(',', 1)))

calibrations = wait_for('calibration_done', clients, TIMEOUT, stop_key='c')
for name in clients:
    print(f'{name}: ' + ('accuracy {} and {} deg, calibrated eyes {}'.format(*calibrations[name].split(','))
                         if name in calibrations else 'no calibration result received'))
clients = {name: clients[name] for name in calibrations}        # go on without those that did not finish
if not clients:
    raise SystemExit('No client completed the calibration.')
print(f'Running with clients: {", ".join(sorted(clients))}')

# Tell each client whose gaze to show
for client in clients:
    others = [{'host': name, 'tracker': trackers[name].split(',', 1),
               'calibratedEyes': [eye == '1' for eye in calibrations[name].split(',')[2]]} for name in clients if name != client]
    outlet.push_sample([f'connect_to,{client},{json.dumps(others)}'])
wait_for('ready_to_go', clients, TIMEOUT)

print('Press g to start the experiment')
start = time.monotonic()
while not is_pressed('g'):
    check_wait(start, TIMEOUT, 'the start of the experiment (g)')
    time.sleep(.01)
outlet.push_sample(['start_exp'])

# When a client is done, the others should no longer show its gaze
results = wait_for('search_time', clients, TIMEOUT, stop_key='x',
                   received=lambda name: outlet.push_sample([f'disconnect_stream,{name}']))
search_times = {name: json.loads(results.get(name, 'null')) for name in clients}      # None if Wally was not found
print('Search times:')
for name, search_time in sorted(search_times.items(), key=lambda item: math.inf if item[1] is None else item[1]):
    print(f'{name}: ' + ('not found' if search_time is None else f'{search_time:.2f} s'))
