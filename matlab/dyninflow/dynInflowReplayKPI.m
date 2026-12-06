function K= dynInflowReplayKPI(t, y_ref, y_qs, y_m, band, t_from)
% Fidelity of a model output against a reference (OpenFAST) relative to the quasi-steady model:
% band-limited RMS errors and their ratio r = RMS_band(ref - model)/RMS_band(ref - qs).
%
% t        time (s), equally spaced
% y_ref, y_qs, y_m   reference, quasi-steady and model series (same units)
% band     [f_lo f_hi] (Hz), default [0.02 0.5]: the band of the P4 failure and the tower mode
% t_from   start of the evaluation (s), default 30; filtering uses the whole series (filtfilt)
%
% K        .rms_band_m, .rms_band_qs, .r, .bias_m, .bias_qs (mean error / mean reference)
if nargin < 5 || isempty(band), band= [0.02 0.5]; end
if nargin < 6, t_from= 30; end
dt= t(2) - t(1);
[b, a]= butter(2, band/(0.5/dt), 'bandpass');
e_m= y_ref(:) - y_m(:); e_qs= y_ref(:) - y_qs(:);
ev= t(:) >= t_from;
fm= filtfilt(b, a, e_m - mean(e_m)); fq= filtfilt(b, a, e_qs - mean(e_qs));
K.rms_band_m= rms(fm(ev)); K.rms_band_qs= rms(fq(ev));
K.r= K.rms_band_m/K.rms_band_qs;
K.bias_m= mean(e_m(ev))/mean(y_ref(ev)); K.bias_qs= mean(e_qs(ev))/mean(y_ref(ev));
