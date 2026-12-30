# Autosub provider fixtures

Offline replies for the provider tests (#191). The words are the recorded evaluation clip
`abar_AmiciziaConHitler` (`tools/autosub-eval/out/probe`), written in each provider's wire format by
`generate.py`: Gemini Interactions (`word_info`, shape confirmed by the live evaluation), whisper.cpp
`-ojf -ml 1` and YouTube json3 automatic captions. whisper word probabilities are illustrative (the
evaluation did not keep them); they are low on purpose for two words so rows get flagged.
