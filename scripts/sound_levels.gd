class_name SoundLevels
extends RefCounted
## Loudness measuring and balancing for the generated sound effects. Every effect is scaled to a target RMS level
## (how loud it sounds on average) with a ceiling on the peak (so nothing clips), so a hover tick, a chime and a jet roar
## sit where they should relative to each other instead of wherever the synthesis happened to land.


## RMS of a 16-bit mono wave, 0 to 1.
static func rms(w: AudioStreamWAV) -> float:
	var d := w.data
	var n := d.size() / 2
	if n == 0:
		return 0.0
	var acc := 0.0
	for i in n:
		var v := float(d.decode_s16(i * 2)) / 32768.0
		acc += v * v
	return sqrt(acc / float(n))


## Largest absolute sample, 0 to 1.
static func peak(w: AudioStreamWAV) -> float:
	var d := w.data
	var n := d.size() / 2
	var p := 0.0
	for i in n:
		p = maxf(p, absf(float(d.decode_s16(i * 2))) / 32768.0)
	return p


## Scales the wave so its RMS is `target_rms`, but never so far that its peak passes `peak_cap`.
## Returns the gain that was applied.
static func normalise(w: AudioStreamWAV, target_rms: float, peak_cap: float = 0.9) -> float:
	if w.format != AudioStreamWAV.FORMAT_16_BITS:
		return 1.0
	var r := rms(w)
	var p := peak(w)
	if r < 0.00001 or p < 0.00001:
		return 1.0
	var gain := minf(target_rms / r, peak_cap / p)
	var d := w.data
	for i in d.size() / 2:
		var v := int(round(float(d.decode_s16(i * 2)) * gain))
		d.encode_s16(i * 2, clampi(v, -32768, 32767))
	w.data = d
	return gain
