function [ loss ] = get_pl_uav( channel_model, fc_GHz, tx_track, rx_track, d_3d, savePath )
    no_F = numel(fc_GHz);
    oF = ones( no_F,1 );
    txPos = tx_track.positions';
    rxPos = rx_track.positions';

    % Calculate the altitude of UAV
    h = tx_track.positions(:,3);
    h_uav = h(1,:);

    % Calculate the distance between Tx and Rx
    d_3d = oF * sqrt( sum( (txPos - rxPos).^2 , 1 ) );
    % Set a minimum distance of 0.1 m to avoid artifacts
    d_3d( d_3d < 0.1 ) = 0.1;

    % Calculate the 2D distance
    d_2dm = oF * sqrt( sum( (txPos([1,2],:) - rxPos([1,2],:)).^2 , 1 ) );
    d_2d = d_2dm(:, 1);

    if h_uav == 0
        error('The height of the UAV can not be set to 0 meters')
    elseif h_uav >= 1.5
        if isfield( channel_model.sim_params.scen_para, 'PL_model' ) && contains(channel_model.sim_params.scen_para.PL_model, 'uav_rma_los')
            if h_uav <= 10
                channel_model.sim_params.scen_para.PL_model = 'dual_slope';
                channel_model.sim_params.scen_para.A1 = 20.478;
                channel_model.sim_params.scen_para.A2 = 40;
                channel_model.sim_params.scen_para.B = 31.741;
                channel_model.sim_params.scen_para.C = 20;
                channel_model.sim_params.scen_para.D = 0.0014;
                channel_model.sim_params.scen_para.E = 13.34;
                channel_model.sim_params.scen_para.hE = 1;
                channel_model.sim_params.scen_para.sig1 = 4;
                channel_model.sim_params.scen_para.sig2 = 6;
                loss = get_pl( channel_model, tx_track, rx_track, fc_GHz, d_3d, savePath );
                %error('The altitude of UAV should be larger than 10m, otherwise the terrestrial communication model 38.901 should be used');
            elseif h_uav > 10 && h_uav <= 300 && (d_2d / 1000) <= 10
                loss = max(channel_model.sim_params.scen_para.A1 + channel_model.sim_params.scen_para.A2 * log10(h_uav),20) * log10( d_3d ) + ...
                channel_model.sim_params.scen_para.B + channel_model.sim_params.scen_para.C*log10( fc_GHz ); 
            else
                error('The altitude of UAV should be <= 300m, and the 2D distance <= 10km'); 
            end

        elseif isfield( channel_model.sim_params.scen_para, 'PL_model' ) && contains(channel_model.sim_params.scen_para.PL_model, 'uav_rma_nlos')
            if h_uav <= 10
                channel_model.sim_params.scen_para.PL_model = 'nlos';
                channel_model.sim_params.scen_para.A1 = 20.478;
                channel_model.sim_params.scen_para.A2 = 40;
                channel_model.sim_params.scen_para.B = 31.741;
                channel_model.sim_params.scen_para.C = 20;
                channel_model.sim_params.scen_para.D = 0.0014;
                channel_model.sim_params.scen_para.E = 13.34;
                channel_model.sim_params.scen_para.hE = 1;
                channel_model.sim_params.scen_para.An = 43.42;
                channel_model.sim_params.scen_para.Bn = 31.755;
                channel_model.sim_params.scen_para.Cn = 20;
                channel_model.sim_params.scen_para.Dn = -15.07;
                channel_model.sim_params.scen_para.D2n = 92.5;
                channel_model.sim_params.scen_para.Fn = -3.1;
                channel_model.sim_params.scen_para.G1n = -3.2;
                channel_model.sim_params.scen_para.G2n = 11.75;
                loss = get_pl(channel_model, tx_track, rx_track, fc_GHz, d_3d, savePath);
                %error('The altitude of UAV should be larger than 10m, otherwise the terrestrial communication model 38.901 should be used');
            elseif h_uav > 10 && h_uav <= 300 && (d_2d / 1000) <= 10
                loss = max(1, channel_model.sim_params.scen_para.A1 + (channel_model.sim_params.scen_para.E + channel_model.sim_params.scen_para.A2 * log10(h_uav)))... 
                * log10( d_3d ) + channel_model.sim_params.scen_para.B + channel_model.sim_params.scen_para.C*log10( fc_GHz );
            else
                error('The altitude of UAV should be <= 300m, and the 2D distance <= 10km');
            end

        elseif isfield( channel_model.sim_params.scen_para, 'PL_model' ) && contains(channel_model.sim_params.scen_para.PL_model, 'uav_uma_los')
            if h_uav <= 22.5
                channel_model.sim_params.scen_para.PL_model = 'dual_slope';
                channel_model.sim_params.scen_para.A1 = 22;
                channel_model.sim_params.scen_para.A2 = 40;
                channel_model.sim_params.scen_para.B = 28;
                channel_model.sim_params.scen_para.C = 20;
                channel_model.sim_params.scen_para.E = 13.34;
                channel_model.sim_params.scen_para.hE = 1;
                loss = get_pl(channel_model, tx_track, rx_track, fc_GHz, d_3d, savePath);
                %error('The altitude of UAV should be larger than 22.5m, otherwise the terrestrial communication model 38.901 should be used');
            elseif h_uav > 22.5 && h_uav <= 300 && (d_2d / 1000) <= 4
                loss = channel_model.sim_params.scen_para.A1 + channel_model.sim_params.scen_para.A2 * log10( d_3d ) + channel_model.sim_params.scen_para.C*log10( fc_GHz );
            else
                error('The altitude of UAV should be <= 300m, and the 2D distance <= 4km');
            end

        elseif isfield( channel_model.sim_params.scen_para, 'PL_model' ) && contains(channel_model.sim_params.scen_para.PL_model, 'uav_uma_nlos')
            if h_uav <= 22.5
                channel_model.sim_params.scen_para.PL_model = 'nlos';
                channel_model.sim_params.scen_para.A1 = 22;
                channel_model.sim_params.scen_para.A2 = 40;
                channel_model.sim_params.scen_para.B = 28;
                channel_model.sim_params.scen_para.C = 20;
                channel_model.sim_params.scen_para.E = 13.34;
                channel_model.sim_params.scen_para.hE = 1;
                channel_model.sim_params.scen_para.An = 39.08;
                channel_model.sim_params.scen_para.Bn = 14.44;
                channel_model.sim_params.scen_para.Cn = 20;
                channel_model.sim_params.scen_para.E3n = -0.6;
                loss = get_pl(channel_model, tx_track, rx_track, fc_GHz, d_3d, savePath);
                %error('The altitude of UAV should be larger than 22.5m, otherwise the terrestrial communication model 38.901 should be used');
            elseif h_uav > 22.5 && h_uav <= 300 && (d_2d / 1000) <= 4
                loss = channel_model.sim_params.scen_para.A1 + (channel_model.sim_params.scen_para.E + channel_model.sim_params.scen_para.A2 * log10(h_uav)) * log10( d_3d ) + channel_model.sim_params.scen_para.B + channel_model.sim_params.scen_para.C*log10( fc_GHz );
            else
                error('The altitude of UAV should be <= 300m, and the 2D distance <= 4km');
            end

        elseif isfield( channel_model.sim_params.scen_para, 'PL_model' ) && contains(channel_model.sim_params.scen_para.PL_model, 'uav_umi_los')
            if h_uav <= 22.5
                channel_model.sim_params.scen_para.PL_model = 'dual_slope';
                channel_model.sim_params.scen_para.A1 = 21;
                channel_model.sim_params.scen_para.A2 = 40;
                channel_model.sim_params.scen_para.B = 32.4;
                channel_model.sim_params.scen_para.C = 20;
                channel_model.sim_params.scen_para.E = 13.34;
                channel_model.sim_params.scen_para.hE = 1;
                loss = get_pl(channel_model, tx_track, rx_track, fc_GHz, d_3d, savePath);
                %error('The altitude of UAV should be larger than 22.5m, otherwise the terrestrial communication model 38.901 should be used');
            elseif h_uav > 22.5 && h_uav <= 300 && (d_2d / 1000) <= 4
                loss = max(-147.55 + 20 * log10(fc_GHz * 1e6) + 20 * log10(d_3d(:,101)), channel_model.sim_params.scen_para.A1 + (channel_model.sim_params.scen_para.E + channel_model.sim_params.scen_para.A2 * log10(h_uav))) * log10( d_3d ) + channel_model.sim_params.scen_para.C*log10( fc_GHz );
            else
                error('The altitude of UAV should be <= 300m, and the 2D distance <= 4km');
            end

        elseif isfield( channel_model.sim_params.scen_para, 'PL_model' ) && contains(channel_model.sim_params.scen_para.PL_model, 'uav_umi_nlos')
            if h_uav <= 22.5
                channel_model.sim_params.scen_para.PL_model = 'nlos';
                channel_model.sim_params.scen_para.A1 = 21;
                channel_model.sim_params.scen_para.A2 = 40;
                channel_model.sim_params.scen_para.B = 32.4;
                channel_model.sim_params.scen_para.C = 20;
                channel_model.sim_params.scen_para.E = 13.34;
                channel_model.sim_params.scen_para.hE = 1;
                channel_model.sim_params.scen_para.An = 35.3;
                channel_model.sim_params.scen_para.Bn = 22.85;
                channel_model.sim_params.scen_para.Cn = 21.3;
                channel_model.sim_params.scen_para.E3n = -0.3;
                loss = get_pl(channel_model, tx_track, rx_track, fc_GHz, d_3d, savePath);
                %error('The altitude of UAV should be larger than 22.5m, otherwise the terrestrial communication model 38.901 should be used');
            elseif h_uav > 22.5 && h_uav <= 300 && (d_2d / 1000) <= 4
                loss = max(1, channel_model.sim_params.scen_para.A1 + (channel_model.sim_params.scen_para.E + channel_model.sim_params.scen_para.A2 * log10(h_uav))) * log10( d_3d ) + channel_model.sim_params.scen_para.C*log10( fc_GHz );
            else
                error('The altitude of UAV should be <= 300m, and the 2D distance <= 4km');
            end
        
        else
            error('Please choose the UAV configuration');
        end
    else
        error('The altitude of UAV should be at least 1.5m')
    end
end
