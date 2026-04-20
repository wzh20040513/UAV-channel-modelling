function get_statisticalProps_system(app, cm, deltaD, owc, tx_track, rx_track, isTx, ris, cm_l)
cla(app.UIAxes_channelCapacity);
cla(app.UIAxes_pdfA);
cla(app.UIAxes_pdfP);
cla(app.UIAxes_AAoAs);

scen_para = cm.sim_params.scen_para;
loop = app.EditField_loop_system.Value;
[~,band,freq_sample] = mf.str2frequencys(app.CallingApp.EditField.Value,app.CallingApp.bandwidth.Value,app.CallingApp.freqSamples.Value);
B = band*1e6;
% freq_sample = app.CallingApp.freqSamples.Value;
% B = app.CallingApp.bandwidth.Value*1e6;
i_rxAntenna = 1;
i_txAntenna = 1;
% 用户索引
i_txUser = str2num(app.DropDown_txUserIndex_system.Value);
i_rxUser = str2num(app.DropDown_rxUserIndex_system.Value);
%SNR
SNR_Max = app.SNRMaximum.Value;
SNR_Min = app.SNRMinimum.Value;
SNR_Interval = app.SNRInterval.Value;

SNR_dB = SNR_Min:SNR_Interval:SNR_Max;
d_waitbar = uiprogressdlg(app.UIFigure,'Title', 'Running', 'Message','Simulation... ...','Cancelable','on');

h_A = []; % 幅度
h_P = []; % 相位

for i_loop = 1: loop
    % First step: Obtain CIR
    [ result, delay, ~, ~]  = cm_gui.get_CIR_main_sps(app.CallingApp, cm, tx_track, rx_track, B, freq_sample);
    if strcmp(app.CallingApp.Model_Selection.Value,'6GPCS')
        if length(cm.sim_params.carrier_frequency)==1
            [H, delay] = mf.result2H(result(i_txUser,i_rxUser,:), delay(i_txUser,i_rxUser,:)); % B5G中的H no_txAntenna * no_rxAntenna * snaps * m*n
            H_CTF = mf.H2ctf(H, freq_sample, B, delay); % H, freq_sample, B, delay,
            h_CIR = ifft(H_CTF, [], 4);
        end
    else
        h_CIR = result{i_txUser, i_rxUser};
        H_CTF = fft(h_CIR,[],4); % calculation based on the CTF matrix
    end

    h_A = [h_A, abs(squeeze(H_CTF(i_txAntenna, i_rxAntenna, 1, :)))];
    h_P = [h_P, angle(squeeze(H_CTF(i_txAntenna, i_rxAntenna, 1, :)))];

    d_waitbar.Value = i_loop/loop;
    if d_waitbar.CancelRequested
        close(d_waitbar);
        return;
    end
end

for i_freq = 1:length(cm.sim_params.carrier_frequency)
    legend_name{i_freq} = [num2str(cm.sim_params.carrier_frequency(i_freq)/1e9),' GHz'];
end

capacity = cp.calc_capacity(h_CIR, SNR_dB, 1);
plot(app.UIAxes_channelCapacity, SNR_dB, capacity);
legend(app.UIAxes_channelCapacity,'off');

% 创建幅度直方图
[hist, edges] = histcounts(h_A, 'BinMethod', 'auto', 'Normalization', 'pdf');
bin_centers = (edges(1:end-1) + edges(2:end)) / 2;
% 绘制幅度PDF
bar(app.UIAxes_pdfA, bin_centers, hist, 'BarWidth', 0.1);
legend(app.UIAxes_pdfA,'off');

% 创建相位直方图
[hist_P, edges_P] = histcounts(h_P, 'BinMethod', 'auto', 'Normalization', 'pdf');
bin_centers_P = (edges_P(1:end-1) + edges_P(2:end)) / 2;
% 绘制相位PDF
bar(app.UIAxes_pdfP, bin_centers_P, hist_P, 'BarWidth', 0.1);
legend(app.UIAxes_pdfP,'off');

%沿天线阵列的los径到达方位角验证球面波特性
tx_antenna = cm.tx_array(i_txUser);
rx_antenna = cm.rx_array(i_rxUser);
tx_pos = tx_track(i_txUser).positions(1,:);
rx_pos = rx_track(i_rxUser).positions(1,:);
antenna_index = rx_antenna.no_elements;
AAoAs = tools.get_AAoA_Los(tx_pos,rx_pos,tx_antenna,rx_antenna);
plot(app.UIAxes_AAoAs, 1:antenna_index, AAoAs);

close(d_waitbar);
end