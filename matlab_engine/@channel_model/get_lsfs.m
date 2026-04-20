function get_lsfs(cm, flag_confs, tx_track, rx_track, savePath, lsf_confs, ssps)
%GET_LSFS 此处显示有关此函数的摘要 
    addpath(genpath(strcat('@channel_model', filesep, 'lsf')));
    addpath(genpath(strcat('@channel_model', filesep, 'ris')));
    scen_para = cm.sim_params.scen_para;
    fc_GHz = cm.sim_params.carrier_frequency' / 1e9;  
    no_F = numel(fc_GHz);
    txPos = tx_track.positions';
    rxPos = rx_track.positions';
    
    % Calculate the distance between Tx and Rx
    d_3d = sqrt( sum( (txPos - rxPos).^2 , 1 ) );
    % Set a minimum distance of 0.1 m to avoid artifacts
    d_3d( d_3d < 0.1 ) = 0.1;
    
    %% 保存结果目录
    if exist(savePath, 'dir')
    else
        mkdir(savePath);
    end
    
    %% 计算
    % PL 
    if flag_confs.lsfs_pl
        mf.add_logs('cm\lsfs\get_lsfs', '用户勾选路径损耗(pathloss)生成选项 ---开始生成---');
        for i = 1 : no_F
            if contains(cm.sim_params.scenarioName, 'VHF_RMa_LoS')
                pathloss(i,:) = get_pl_trop(cm, tx_track, rx_track, fc_GHz(i), d_3d, savePath,ssps);
            else
                pathloss(i,:) = get_pl(cm, tx_track, rx_track, fc_GHz(i), d_3d, savePath);
            end
        end
        
        strName = strcat(savePath, filesep, 'pathloss', '.mat');
        save(strName, 'pathloss' );
        mf.add_logs('cm\lsfs\get_lsfs', ['路径损耗(pathloss)结果已保存到：', strName]);
    else
        mf.add_logs('cm\lsfs\get_lsfs', '用户未勾选路径损耗(pathloss)生成选项');
    end
    
    % 阻挡loss
    if flag_confs.lsfs_bl
        mf.add_logs('cm\lsfs\get_lsfs', '用户勾选阻挡损耗(blockloss)生成选项 ---开始生成---');
        antAngel = [0,0,0];
        for i = 1 : no_F
            blockloss(i,:) = get_bl_modelA(cm, rxPos, antAngel, ssps, fc_GHz(i));    
        end

        strName = strcat(savePath, filesep, 'blockloss', '.mat');
        save(strName, 'blockloss' );
        mf.add_logs('cm\lsfs\get_lsfs', ['阻挡损耗(blockloss)结果已保存到：', strName]);
    else
        mf.add_logs('cm\lsfs\get_lsfs', '用户未勾选阻挡损耗(blockloss)生成选项');
    end
    
    % 大气吸收loss
    if flag_confs.lsfs_al
        mf.add_logs('cm\lsfs\get_lsfs', ['用户勾选大气吸收损耗生成选项, fc_GHz = ', num2str(fc_GHz'), ' GHz ---开始生成---']);
        strName = strcat(savePath, filesep, 'atmospheric attenuation', '.mat');
        % 3GPP TR 38.901中fc在 0-52 GHz 以及 68-100 GHz的时候alfa_f为0，直接返回0，后续不再计算
        for i = 1 : no_F
            pl_t(i,:) = gaspl (d_3d, fc_GHz(i)*1e9, lsf_confs.T, lsf_confs.P, lsf_confs.W);
        end
        save (strName, 'pl_t' );
        mf.add_logs('cm\lsfs\get_lsfs', ['大气吸收损耗(atmosphericAttenuation)结果已保存到：', strName]);
    else
        mf.add_logs('cm\lsfs\get_lsfs', ['频率太高或设置为不考虑大气吸收损耗, fc_GHz = ', num2str(fc_GHz')]);
    end

    % 计算降雨衰减
    if isfield(lsf_confs, 'R') && flag_confs.lsfs_ot && (contains(savePath,'UMi') || contains(savePath,'UMa') || contains(savePath,'RMa')) && ~contains(savePath,'VHF')
        rain_rate =  lsf_confs.R;
        if rain_rate < 0 || rain_rate > 200 || isnan(rain_rate)
            error('The rainfall rate is improper, please reset.')
        end
        for n = 1 : no_F
            for i = 1:size(txPos,2)
                link_pos(:,i) = txPos(:,i) - rxPos(:,i);
                elev(i) = atan2(abs(link_pos(3,i)),sqrt(link_pos(1,i).^2+link_pos(2,i).^2))/ pi * 180;
                pl_r(n,i) = rainpl(d_3d(i), fc_GHz(n) * 1e9, rain_rate, elev(i)).';  % dB
            end
        end
        save(strcat(savePath, filesep, 'rain attenuation', '.mat'), 'pl_r' );
    else
        pl_r = zeros(1,length(d_3d));
        mf.add_logs('cm\lsf\get_pl', '未设置降雨速率rain rate(mm/h)的值或其值为0, 不进行雨水衰落计算');
    end
    if flag_confs.lsfs_ot(1) && (contains(savePath,'Satellite'))
        cfg = p618Config;
        cfg.Frequency = cm.sim_params.carrier_frequency;
        link_pos = txPos(:,1) - rxPos(:,1);
        elev = atan2(abs(link_pos(3)),sqrt(link_pos(1).^2+link_pos(2).^2))/ pi * 180;
        cfg.ElevationAngle = elev;
        if elev < 5
            cfg.ElevationAngle = 5;
        else
            cfg.ElevationAngle = elev;
        end
        cfg.Latitude =  flag_confs.La;
        cfg.Longitude = flag_confs.Lo;
        pl618 =  cfg.p618PropagationLosses('StationHeight',0.5,...
            'WaterVaporDensity',2.8,...
            'TotalColumnarContent',1.4,...
            'WetSurfaceRefractivity',1.2);
        l = ones(1,size(txPos,2));
        pl_t = pl618.At*l;%Total atmospheric attenuation (in dB)
        pl_g = pl618.Ag*l;%Gaseous attenuation (in dB)
        pl_c = pl618.Ac*l;%Cloud and fog attenuation (in dB)
        pl_r = pl618.Ar*l;%Rain attenuation (in dB)
        pl_s = pl618.As*l;%Attenuation due to tropospheric scintillation (in dB)
		
        if isempty(savePath)
            mf.add_logs('cm\lsfs\get_lsfs', 'savePath 为空，结果不需要保存');
        else
            if exist(savePath, 'dir')
            else
                mkdir(savePath);
            end
            save(strcat(savePath, filesep, 'atmospheric attenuation', '.mat'), 'pl_t' );
            save(strcat(savePath, filesep, 'rain attenuation', '.mat'), 'pl_r' );
            save(strcat(savePath, filesep, 'gaseous attenuation', '.mat'), 'pl_g' );
            save(strcat(savePath, filesep, 'cloud and fog attenuation', '.mat'), 'pl_c' );
            save(strcat(savePath, filesep, 'tropospheric attenuation', '.mat'), 'pl_s' );
            save(strcat(savePath, filesep, 'elev', '.mat'), 'elev');
            % mf.add_logs('cm\lsfs\get_lsfs', ['大气层吸收损耗（atmosphericAttenuation）,雨水衰落损耗（rainAttenuation）已保存到', savePath,'文件夹中']);
        end
    end  

    % o2i loss
    if flag_confs.o2i
        mf.add_logs('cm\lsfs\get_lsfs', '用户勾选o2i损耗生成选项 ---开始生成---');
        [o2i_loss, ~] = get_o2i_loss( cm, '3GPP_38.901', rxPos, txPos, scen_para.SC_lambda);
        save (strcat(savePath, filesep, 'o2iloss', '.mat'), 'o2i_loss' );
    else
        mf.add_logs('cm\lsfs\get_lsfs', '用户未选择o2i损耗生成或本场景不支持此损耗计算');
    end
end