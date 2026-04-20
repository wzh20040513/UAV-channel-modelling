function PL_G = get_pl_groundWave(scen_para, fc, tx_track, rx_track)

%   为了跟其他的频段和场景统一，此处传进来的是 fc单位是 GHz， 而下面的操作中，fc单位是MHz，所以要乘1e3
    fc_MHz = fc * 1e3;
    ht = zeros(length(tx_track.positions), 1);
    hr = zeros(length(rx_track.positions), 1);
    % 如果hr大于ht，可以调换一下两个值，变成上行链路 -- 赖凡
    for i = 1:length(rx_track.positions)
        if tx_track.positions(:,3,:) >= rx_track.positions(:,3,:)
            ht(i) = tx_track.positions(i,3,:);
            hr(i) = rx_track.positions(i,3,:);
        else
            hr(i) = tx_track.positions(i,3,:);
            ht(i) = rx_track.positions(i,3,:);
        end
    end
    
    txPos = tx_track.positions';
    rxPos = rx_track.positions';
    d_3d = sqrt( sum( (txPos - rxPos).^2 , 1 ) )';
    alpha = (1.1*log10(fc_MHz)-0.7).*hr-(1.56*log10(fc_MHz)-0.8);
    PL_G = scen_para.gwA*log10(fc_MHz)+scen_para.gwB.*log10(ht)-alpha+(scen_para.gwC-scen_para.gwD.*log10(ht)).*log10(d_3d);
end