# Writes the WAV files of fixtures/audio/decode.json: integer PCM in fixed patterns that reach both ends of each
# format's range, for comparing ent_audio's decoding with Chrome's decodeAudioData.
#
# Usage: python3 tool/reference/audio/wav_files.py

import json
import struct
from pathlib import Path

root = Path(__file__).resolve().parents[3]
doc = json.loads((root / 'fixtures/audio/decode.json').read_text())


def sample(c, i, bits):
    top = 2 ** (bits - 1)

    # The first frames hold the extremes and their neighbours, the rest a pattern across the range.
    edges = [-top, -top + 1, -1, 0, 1, top - 2, top - 1]

    if i < len(edges):
        return edges[(i + c) % len(edges)]

    return ((i * 7919 + c * 104729) % (2 * top - 1)) - top + 1


for name, wav in doc['scenarios'].items():
    if 'file' in wav:
        continue

    bits = wav['bits']
    channels = wav['channels']
    frames = []

    for i in range(wav['length']):
        for c in range(channels):
            value = sample(c, i, bits)

            if bits == 8:
                frames.append(struct.pack('<B', value + 128))
            elif bits == 16:
                frames.append(struct.pack('<h', value))
            else:
                frames.append(struct.pack('<i', value)[:3])

    data = b''.join(frames)
    block = channels * bits // 8
    header = b'RIFF' + struct.pack('<I', 36 + len(data)) + b'WAVEfmt ' + struct.pack(
        '<IHHIIHH', 16, 1, channels, wav['rate'], wav['rate'] * block, block, bits) + b'data' + struct.pack('<I', len(data))
    (root / 'fixtures/audio/decode' / (name + '.wav')).write_bytes(header + data)
