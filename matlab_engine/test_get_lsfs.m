function [pathloss, gasloss] = test_get_lsfs(cm)        
    % 计算大尺度衰落
    addpath(genpath(strcat('@channel_model', filesep, 'lsf'))); % 保险意见加一下路径
    
    fc_GHz = cm.sim_params.carrier_frequency' / 1e9;
    txPos = cm.tx_track.positions';
    rxPos = cm.rx_track.positions';
    
    % Calculate the distance between Tx and Rx
    d_3d = sqrt( sum( (txPos - rxPos).^2 , 1 ) );
    % Set a minimum distance of 0.1 m to avoid artifacts
    d_3d( d_3d < 0.1 ) = 0.1;
    
    disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' [cm\lsfs\get_lsfs] - ', '生成大尺度衰落路径损耗pl'));
    pathloss = get_pl(cm, cm.tx_track, cm.rx_track, fc_GHz, d_3d);

    if ~contains(cm.sim_params.scenarioName, cm.sim_params.scenario_SKYWAVE)
        % 大气吸收损耗，短波频段计算不计算
        lsf_confs.T = 15;
        lsf_confs.P = 101300.0;
        lsf_confs.W = 7.5;
        gasloss = gaspl(d_3d, fc_GHz*1e9, lsf_confs.T, lsf_confs.P, lsf_confs.W);

    end
    % 可以自行修改上面的计算方法和增加其他的大尺度衰落计算
end