% AFDM 导频辅助信道估计复现总控
clear; clc; close all;
projectRoot = fileparts(mfilename('fullpath'));
addpath(genpath(projectRoot));

choice = menu('AFDM pilot-aided channel estimation', ...
    'Fig. 6: threshold comparison (SPA)', ...
    'Fig. 7: threshold sweep', ...
    'Fig. 8: pilot-SNR comparison', ...
    'Fig. 9: SPA versus MPA', ...
    'Fig. 10: 2x2 MIMO SPA', ...
    'Fig. 11: 2x2 AFDM versus OTFS (ideal CSI)');

switch choice
    case 1, run_threshold_comparison;
    case 2, run_threshold_sweep;
    case 3, run_pilot_snr_comparison;
    case 4, run_spa_mpa_comparison;
    case 5, run_mimo_2x2;
    case 6, run_afdm_otfs_ideal_comparison;
end
