# Korean running voice recordings

These are AI-generated voice clips made from the published Supertonic 3
model and fixed preset voice styles M1, M5, F1, and F5. The model weights
are not included in this resource folder.

- Model: https://huggingface.co/Supertone/supertonic-3
- Model snapshot: `724fb5abbf5502583fb520898d45929e62f02c0b`
- License: BigScience Open RAIL-M, reproduced in LICENSE-SUPERTONIC.txt.
- Generation: Supertonic Python SDK 1.3.1, Korean, 1.05 speed,
  44,100 Hz source audio, AAC mono 48 kbps.
- Generator: scripts/generate-running-voice-packs.py

Each voice contains 152 individually encoded clips. Its JSON file indexes
each M4A clip's offset and length in the corresponding binary pack.

| Voice | Encoded bytes |
| --- | ---: |
| M1 | 1,558,677 |
| M5 | 1,509,998 |
| F1 | 1,500,345 |
| F5 | 1,562,529 |

All clip ranges are contiguous and validated. The longest supported
composed split cue across these four voices is 8.73 seconds.
