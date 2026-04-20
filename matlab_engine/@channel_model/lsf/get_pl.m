function [ loss ] = get_pl( channel_model, tx_track, rx_track, fc_GHz, d_3d, savePath )
%GET_PL 此处显示有关此函数的摘要
%   loss ：The path loss in [dB]
    
    if ~exist('savePath', 'var') || isempty(savePath)
        savePath = '';
    end
    
    if ~exist('d_3d', 'var')
        no_F = numel(fc_GHz);
        oF = ones( no_F,1 );
        txPos = tx_track.positions';
        rxPos = rx_track.positions';

        % Calculate the distance between Tx and Rx
        d_3d = oF * sqrt( sum( (txPos - rxPos).^2 , 1 ) );
        % Set a minimum distance of 0.1 m to avoid artifacts
        d_3d( d_3d < 0.1 ) = 0.1;
    end
    
    scen_para = channel_model.sim_params.scen_para;
    no_F = numel(fc_GHz);
    oF = ones( no_F,1 );
    nP = size( rx_track.positions', 2 );
    oP = ones(1,nP);
    
    txPos = tx_track.positions';
    rxPos = rx_track.positions';
     
    % Calculate the 2D distance
    d_2d = oF * sqrt( sum( (txPos([1,2],:) - rxPos([1,2],:)).^2 , 1 ) );
            
    if strfind(channel_model.sim_params.scenarioName, channel_model.sim_params.scenario_SATELLITE)
        % Set defaults
        if ~isfield( scen_para, 'A' );   scen_para.A = 20;            end
        if ~isfield( scen_para, 'B' );   scen_para.B = 32.45;         end
        if ~isfield( scen_para, 'C' );   scen_para.C = 20;            end
        if ~isfield( scen_para, 'D' );   scen_para.D = 0;             end
        if ~isfield( scen_para, 'usePLa' ); scen_para.usePLa = 1;     end

        % % Athmospheric attenuation at zenith angle
        % % Frequency values
        % zenith_att(1,:) = [ 1, 1.99, 2.97, 3.96, 4.95, 5.92, 6.87, 7.87, 8.83, 9.77, 11.03, 12.32, 13.17, 14.44,...
        %     15.65, 16.37, 17.18, 18.03, 18.8, 19.34, 19.91, 20.42, 20.71, 21.16, 21.49, 21.7, 22.09, 22.52, 22.99,...
        %     23.98, 24.93, 26.13, 27.38, 29.18, 30.44, 32.18, 33.8, 36.09, 38.87, 40.59, 42.33, 44, 44.96, 47.2,...
        %     48.42, 49.42, 50.17, 50.96, 51.73, 52.62, 53.32, 53.6, 53.75, 54.06, 54.38, 55.12, 55.73, 56.54,...
        %     56.97, 57.52, 58.01, 58.18, 58.33, 58.62, 58.99, 59.38, 59.57, 59.84, 60.27, 60.59, 60.93, 61.22,...
        %     61.44, 61.93, 62.27, 63.34, 64.27, 65.42, 66.35, 67.19, 68.16, 69.22, 70.33, 71.66, 73.53, 75.28,...
        %     77.48, 80.64, 83.77, 87.07, 92.1, 96.39, 100];
        % % Attenuation values
        % zenith_att(2,:) = [ 0.03, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.05, 0.05, 0.05, 0.06, 0.06, 0.07, 0.08,...
        %     0.09, 0.11, 0.13, 0.16, 0.19, 0.23, 0.28, 0.35, 0.4, 0.46, 0.51, 0.52, 0.52, 0.49, 0.44, 0.36, 0.3,...
        %     0.26, 0.24, 0.23, 0.24, 0.25, 0.27, 0.32, 0.4, 0.46, 0.56, 0.68, 0.8, 1.16, 1.53, 2.18, 2.99, 4.47,...
        %     8.08, 15.49, 30.37, 39.94, 47.33, 60.66, 80.97, 102.6, 120.55, 137.92, 144.01, 149.57, 153.68, 155.18,...
        %     156.63, 157.9, 158.81, 157.57, 156.04, 151.64, 141.33, 130.52, 119.21, 97.42, 68, 52.74, 39.81, 17.77,...
        %     8.61, 4.2, 2.8, 2.19, 1.69, 1.42, 1.22, 1.07, 0.93, 0.85, 0.79, 0.75, 0.74, 0.75, 0.81, 0.87, 0.97];
        % 
        % % PL = A * log10( d3D[m] ) + B + C * log10( f[GHz] ) + D * log10( alpha_rad ) + PLa
        % 
        % Elevation angle in [rad]
        alpha = asin( txPos(3,:)./d_3d );
        % 
        % % Calculate athmospheric attenuation
        % if scen_para.usePLa
        %    PLa = mf.interp( zenith_att(1,:), 0, zenith_att(2,:), fc_GHz )' ./ sin(alpha);
        % else
        %    PLa = zeros( 1,nP );                
        % end    
        elev = alpha/pi*180;
        index =  min (9, max(1,round(elev(1)/10)));
        CL = channel_model.sim_params.scen_para.CL(index);
        pl = scen_para.A * log10(d_3d) + scen_para.B + scen_para.C * log10(fc_GHz) * oP +...
            scen_para.D * log10( alpha )+CL;
        loss = pl;
        if isempty(savePath)
           mf.add_logs('cm\lsfs\get_lsfs', 'savePath 为空，结果不需要保存');
        else
            if exist(savePath, 'dir')
            else
                mkdir(savePath);
            end
            save(strcat(savePath, filesep, 'pathloss_only', '.mat'), 'pl' );
            % mf.add_logs('cm\lsfs\get_lsfs', ['大气层吸收损耗（atmosphericAttenuation）,雨水衰落损耗（rainAttenuation）已保存到', savePath,'文件夹中']);
        end
    
    elseif strfind(channel_model.sim_params.scenarioName, channel_model.sim_params.freqband_SHORTWAVE)
        if contains(shortwave_mode_decision(fc_GHz, rxPos(3,1), txPos(3,1), d_2d(1)), 'Groundwave')
            % 按照初始时刻的位置关系确定传播模式
            loss = get_pl_groundWave(scen_para, fc_GHz, tx_track, rx_track);
        else
            loss = get_pl_skyWave(channel_model, fc_GHz, tx_track, rx_track);
        end
        
    elseif strfind(channel_model.sim_params.scenarioName, channel_model.sim_params.freqband_THZ)
        loss = 82.37 + 20 * log10(d_2d);                                     % office pass loss
    elseif strfind(channel_model.sim_params.scenarioName, channel_model.sim_params.scenario_RIS)
        %% RIS
        loss = get_pl_ris(channel_model, fc_GHz, tx_track, rx_track);
        %% UAV
    elseif ~isempty(strfind(channel_model.sim_params.scenarioName, channel_model.sim_params.scenario_UAV)) ...
        && ~contains(scen_para.PL_model, 'dual_slope') && ~contains(scen_para.PL_model, 'nlos')
        loss = get_pl_uav( channel_model, fc_GHz, tx_track, rx_track, d_3d, savePath );
    elseif isfield( scen_para, 'PL_model' ) && contains(scen_para.PL_model, 'dual_slope')
        % Set defaults
        if ~isfield( scen_para,'A1' );    scen_para.A1 = scen_para.A;         end
        if ~isfield( scen_para,'A2' );    scen_para.A2 = scen_para.A1;        end
        if ~isfield( scen_para,'C' );     scen_para.C = 0;              end
        if ~isfield( scen_para,'D' );     scen_para.D = 0;              end
        if ~isfield( scen_para,'hE' );    scen_para.hE = 0;             end

        hBS = txPos(3,:);           % BS height
        hBS(hBS < 1.1 * scen_para.hE) = 1.1 * scen_para.hE;
        hBS(hBS < 0.1) = 0.1;

        hMS = rxPos(3,:);           % MS height
        hMS(hMS < 1.1 * scen_para.hE) = 1.1 * scen_para.hE;
        hMS(hMS < 0.1) = 0.1;

        % Breakpoint Distance
        dBP    = scen_para.E * fc_GHz * ((hBS - scen_para.hE) .* (hMS - scen_para.hE));
        dBP_3D = sqrt( dBP.^2 + repmat( (hBS-hMS).^2, no_F, 1 ) );

        % Path loss
        loss     = scen_para.A1*log10( d_3d )   + scen_para.B + scen_para.C*log10( fc_GHz )*oP + scen_para.D* d_3d;
        loss_dBP = scen_para.A1*log10( dBP_3D ) + scen_para.B + scen_para.C*log10( fc_GHz )*oP + scen_para.D* dBP_3D;
        loss_2   = loss_dBP + scen_para.A2 * log10( d_3d ./ dBP_3D );
        loss( d_2d > dBP ) = loss_2( d_2d > dBP );

    elseif isfield( scen_para, 'PL_model' ) && contains(scen_para.PL_model, 'nlos')
        %	PLn =   A * log10( d3d )
        %		 +  B
        %		 +  C * log10( fc )
        %		 +  D * log10( hBS + Dx )
        %		 + D1 * log10( hBS ) / hBS
        %		 + D2 * log10( hBS ) / hBS^2
        %		 + D3 * hBS
        %		 +  E * log10( hUT )
        %		 + E1 * log10( hUT ) / hUT
        %		 + E2 * log10( hUT ) / hUT^2
        %        + E3 * hUT
        %		 +  F * log10( hBS ) * log10( d3d )
        %		 + G1 * log10^2( G2 * hUT )

        % Set defaults
        if ~isfield( scen_para,'Cn' );    scen_para.Cn = 0;             end
        if ~isfield( scen_para,'Dn' );    scen_para.Dn = 0;             end
        if ~isfield( scen_para,'D1n' );   scen_para.D1n = 0;            end
        if ~isfield( scen_para,'D2n' );   scen_para.D2n = 0;            end
        if ~isfield( scen_para,'D3n' );   scen_para.D3n = 0;            end
        if ~isfield( scen_para,'En' );    scen_para.En = 0;             end
        if ~isfield( scen_para,'E1n' );   scen_para.E1n = 0;            end
        if ~isfield( scen_para,'E2n' );   scen_para.E2n = 0;            end
        if ~isfield( scen_para,'E3n' );   scen_para.E3n = 0;            end
        if ~isfield( scen_para,'Fn' );    scen_para.Fn = 0;             end
        if ~isfield( scen_para,'G1n' );   scen_para.G1n = 0;            end
        if ~isfield( scen_para,'G2n' );   scen_para.G2n = 1;            end

        % Get values from dual-slope LOS model
        channel_model.sim_params.scen_para.PL_model = 'dual_slope';
        loss_1 = get_pl( channel_model, tx_track, rx_track, fc_GHz, d_3d, savePath);

        hBS = txPos(3,:);           % BS height
        hBS(hBS < 0.1) = 0.1;
        hBS = oF * hBS;

        hMS = rxPos(3,:);           % MS height
        hMS(hMS < 0.1) = 0.1;
        hMS = oF * hMS;

        % NLOS model
        loss = scen_para.An * log10(d_3d) + scen_para.Bn + scen_para.Cn * log10(fc_GHz) * oP ...
            + scen_para.Dn * log10(hBS) + scen_para.D1n * (log10(hBS)./hBS) + scen_para.D2n * (log10(hBS)./hBS.^2) + scen_para.D3n * hBS ...
            + scen_para.En * log10(hMS) + scen_para.E1n * log10(hMS)./hMS + scen_para.E2n * log10(hMS)./hMS.^2 + scen_para.E3n * hMS...
            + scen_para.Fn * log10(hBS) .* log10(d_3d) ...
            + scen_para.G1n * ( log10( scen_para.G2n * hMS ) ).^2;

        loss( loss_1>loss ) = loss_1( loss_1>loss );
    else
        loss = scen_para.A * log10(d_3d) + scen_para.B + scen_para.C * log10(fc_GHz) * oP;
    end
end