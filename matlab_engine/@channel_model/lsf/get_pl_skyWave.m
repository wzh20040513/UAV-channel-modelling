function PL_S = get_pl_skyWave(channel_model, fc, tx_track, rx_track)

%%   为了跟其他的频段和场景统一，此处传进来的是 fc单位是 GHz， 而下面的操作中，fc单位是MHz，所以要乘1e3
    shortwave_confs = channel_model.sim_params.short_wave;
    Re = shortwave_confs.Re; 
    n = shortwave_confs.n;
    h_E = shortwave_confs.h_E;
    h_F1 = shortwave_confs.h_F1;
    h_F2 = shortwave_confs.h_F2;
    fc_MHz = fc * 1e3;
    txPos = tx_track.positions';
    rxPos = rx_track.positions';
    d_3d = sqrt( sum( (txPos - rxPos).^2 , 1 ) )';

%%  基础参数
    d = d_3d./n; %单跳距离
    Delta_E = atan(cot(d/(2*Re))-Re/(h_E+Re)*csc(d/(2*Re)));   %E层仰角
    Delta_F1 = atan(cot(d/(2*Re))-Re/(h_F1+Re)*csc(d/(2*Re))); %F1层仰角
    Delta_F2 = atan(cot(d/(2*Re))-Re/(h_F2+Re)*csc(d/(2*Re))); %F2层仰角
    
    Delta_E(Delta_E(:)<0) = 0; 
    Delta_F1(Delta_F1(:)<0) = 0; 
    Delta_F2(Delta_F2(:)<0) = 0; 

    day = channel_model.sim_params.day;
    latitude =channel_model.sim_params.latitude;    %北半球为正值
    solar_declination = asin(sin(2*pi*day/365)*sin(deg2rad(23.43)));%太阳赤纬
    
    R12 = channel_model.sim_params.R12;%http://www.sepc.ac.cn/SCF_chn.php 根据网站可查
    Fai12 = 63.7 + 0.728*R12 + 8.9*1e-4*R12^2;
    hour = channel_model.sim_params.hour;
    solar_hour_angle = pi/6*(hour-12);%太阳时角
    SZA = acos(sin(latitude)*sin(solar_declination)+cos(latitude)*cos(solar_hour_angle)*cos(solar_declination));%太阳天顶角

%%  自由空间传播损耗L0
    L0 = 32.4+20*log(fc_MHz)+20*log(d_3d/1000);%正值为损耗

%%  地面反射损耗Lg
    epsilon = 10;   %地面相对介电常数
    for i=1:length(n)
        Delta(i) = (Delta_F2(i)+Delta_F1(i)+Delta_E(i))/sum(sum(Delta_E(i)~=0)+sum(Delta_F1(i)~=0)+sum(Delta_F2(i)~=0));
    end
    Rv = (epsilon*sin(Delta)-sqrt(epsilon-(cos(Delta)).^2))./(epsilon*sin(Delta)+sqrt(epsilon-(cos(Delta)).^2));
    Rh = (sin(Delta)-sqrt(epsilon-(cos(Delta)).^2))./(sin(Delta)+sqrt(epsilon-(cos(Delta)).^2));
    Lg = -sum(10*log((Rv.^2+Rh.^2)/2));

%%  判可分子径数，即天波中的簇数
%     path_num = cal_shortwave_pathnum(fc_MHz, MUF_E, MUF_F1, MUF_F2, d_3d);

%%  电离层吸收损耗
    I = (1+0.0037*R12)*cos((0.881*SZA)^1.3);%吸收系数
    Bx = channel_model.sim_params.Bx;%磁感应强度
    e = shortwave_confs.e;%电子电荷
    m = shortwave_confs.m;%电子质量
    fH_MHz = e*Bx/(2*pi*m)*1e-3;%磁旋谐振频率的平均值

    Li = mean((677.2*csc(pi/2-Delta))/((fc_MHz+fH_MHz)^2+10.2)*I);

%%  其他损耗
    if hour<=4||hour>22
        L = 18;
    elseif hour>4&&hour<=10
        L = 16.6;
    elseif hour>10&&hour<=16
        L = 15.4;
    else
        L = 16.6;
    end

%%  天波损耗总和
    PL_S = L0+Li+Lg+L;

    