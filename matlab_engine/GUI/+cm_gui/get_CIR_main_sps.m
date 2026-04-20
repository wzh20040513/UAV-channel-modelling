function [ result, delay, lsps, ssps ] = get_CIR_main_sps(app, cm, tx_track, rx_track, bandwidth, freq_sample)
% 在一键展示某个域的统计特性功能专用方法
if ~exist('bandwidth', 'var')
    bandwidth = 100;
end
if ~exist('freq_sample', 'var')
    freq_sample = 100;
end

B = bandwidth(1);
switch app.Model_Selection.Value
    case '6GPCS'
        SoS = cm.get_lsf_SOS(cm.decorr_dist);
        [result, delay, lsps, ssps] = cm.get_CIR(SoS);
    case {'3GPP TR 38.901','3GPP TR 36.777','3GPP TR 37.885','3GPP TR 38.811','IMT2020'}
        ori_scp = cm.sim_params.scen_para;
        [ result1, delay1, lsps, ssps ] = cm.get_CIR_3GPP(tx_track, rx_track, ori_scp,0);

        result = cell(size(result1,1),size(result1,2),size(result1,4));
        delay = cell(size(result1,1),size(result1,2),size(result1,4));
        for i_user_tx = 1:size(result,1)
            for i_user_rx = 1:size(result,2)
                for i_freq = 1:size(result,4)
                    H1 = result1{i_user_tx,i_user_rx,:,i_freq};
                    delay11 = delay1{i_user_tx,i_user_rx,:,i_freq};
                    H_CTF = mf.H2ctf(H1, freq_sample(1), B, delay11);
                    h = ifft(H_CTF,[],4);
                    result{i_user_tx,i_user_rx,i_freq} =  h; % result: no_txAntenna * no_rxAntenna * snaps * delays
                    delay{i_user_tx,i_user_rx,i_freq} =  delay11; % result: no_txAntenna * no_rxAntenna * snaps * rays
                end
            end
        end
end
end

