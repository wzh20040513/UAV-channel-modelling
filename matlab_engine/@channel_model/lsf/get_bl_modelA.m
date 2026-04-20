function [loss] = get_bl_modelA(channel_model, rxPos, antAngel, ssps, fc_GHz)
    num_P = size(rxPos,2);
    loss = zeros(1,num_P);
    f_c = fc_GHz*1e9;

    scen_para = channel_model.sim_params.scen_para;
    x_sb = scen_para.BL_x_sb; y_sb = scen_para.BL_y_sb;
    theta_sb1 = scen_para.BL_theta_sb; phi_sb1 = scen_para.BL_phi_sb;
    x_min = scen_para.BL_x_min; x_max = scen_para.BL_x_max;
    y_min = scen_para.BL_y_min; y_max = scen_para.BL_y_max;
    theta_min = scen_para.BL_theta_min; theta_max = scen_para.BL_theta_max;
    phi_min = scen_para.BL_phi_min; phi_max = scen_para.BL_phi_max;
    r_k = scen_para.BL_r;

    for i = 1 : num_P
        if isfield(ssps,'AoA')
            phi_AOA = ssps.AoA;
            theta_ZOA = ssps.EoA;
        else
            rxCluPos.x = reshape(ssps{i}.xR(1,1,:),1,[]);
            rxCluPos.y = reshape(ssps{i}.yR(1,1,:),1,[]);
            rxCluPos.z = reshape(ssps{i}.zR(1,1,:),1,[]);
            [phi_AOA, theta_ZOA, ~] = cart2sph(rxCluPos.x, rxCluPos.y, rxCluPos.z);
        end
        [~, phi_AOA1, theta_ZOA1, ~] = calc_ant_rotation(antAngel(3), antAngel(2), antAngel(1), phi_AOA, theta_ZOA);
        phi_AOA1 = rad2deg(phi_AOA1); theta_ZOA1 = rad2deg(theta_ZOA1);
        loss(i) = loss(i) + ModelA(phi_sb1,theta_sb1,x_sb,y_sb,phi_AOA1,theta_ZOA1,theta_ZOA,phi_AOA,f_c,x_min,x_max,y_min,y_max,theta_min,theta_max,phi_min,phi_max,r_k);
    end
end

%% This program is used for Blockage model A in 3GPP TR 38.901

% theta_sb1, phi_sb1: elevation and azimuth angles of self-blocking regions
% x_sb, y_sb: azimuth and elevation angular span of self-blocking regions
% r: distance between the user terminal and the blocker
% phi_AOA1, theta_ZOA1: azimuth angle of arrival and zenith angle of arrival in local coordinate system  %count
% phi_AOA, theta_ZOA: azimuth angle of arrival and zenith angle of arrival in global coordinate system H
% f_c: operating frequency
% x_min,y_min,x_max,y_max,theta_min,theta_max,phi_min,phi_max: 
% min and max of x, y, theta, phi of non-self-blocking region in degrees

function loss = ModelA(phi_sb1,theta_sb1,x_sb,y_sb,theta_ZOA1,phi_AOA1,theta_ZOA,phi_AOA,f_c,x_min,x_max,y_min,y_max,theta_min,theta_max,phi_min,phi_max,r_k)

K=4;        % number of non-self-blocking regions
c=3e8;
lambda=c./f_c; % wavelength
% L_dB=0;

length_AOA=length(phi_AOA);
% x=zeros(1,K);
% y=zeros(1,K);   
% theta=zeros(1,K);
% phi=zeros(1,K);
L_dB=zeros(1,length_AOA);
%L_sb=zeros(1,length_AOA);
    
%% The attenuation of each cluster due to self-blocking
index_sb = (abs(phi_AOA1-phi_sb1)<x_sb/2) & (abs(theta_ZOA1-theta_sb1)<y_sb/2);
L_sb = 30*index_sb;
% for i=1:length_AOA
%         if abs(phi_AOA1(i)-phi_sb1)<x_sb/2 && abs(theta_ZOA1(i)-theta_sb1)<y_sb/2
%             L_sb(i)=30;
%         else
%             L_sb(i)=0;
%         end
% end

%% The attenuation of each cluster due to the K=4 non-self-blocking regions
for i=1:length_AOA
    for k=1:K
        x=(x_min+rand(1).*(x_max-x_min))/360*2*pi;   % azimuth and elevation angular span of K=4 non-self-blocking regions
        y=(y_min+rand(1).*(y_max-y_min))/360*2*pi;   
        theta=(theta_min+rand(1).*(theta_max-theta_min))/360*2*pi;            % elevation and azimuth angles of K=4 non-self-blocking regions
        phi=(phi_min+rand(1).*(phi_max-phi_min))/360*2*pi; 

        index_x = abs(phi_AOA - phi) < x;
        %% bug
        index_y = gap_az(theta_ZOA , theta) < y;
        index_nsb = index_x & index_y;
        
        if sum(sum(squeeze(index_nsb),1))
        A1 = phi_AOA(index_nsb) - (phi + x/2);
        A2 = phi_AOA(index_nsb) - (phi - x/2);
        E1 = theta_ZOA(index_nsb) - (theta + y/2);
        E2 = theta_ZOA(index_nsb) - (theta - y/2);
     
        % the signs for A1/A2/E1/E2
        sign_A1 = -1 + double((A2 > x & A2 <= 1.5 * x));
        sign_A1(sign_A1 ~= 0) = - sign_A1(sign_A1 ~= 0);
        sign_A2 = -1 + double((A2 > - x/2 & A2 <= 0));
        sign_A2(sign_A2 ~= 0) = - sign_A2(sign_A2 ~= 0);
        sign_E1 = -1 + double((E2 > y & E2 <= 1.5 * y));
        sign_E1(sign_E1 ~= 0) = - sign_E1(sign_E1 ~= 0);
        sign_E2 = -1 + double((E2 > - y/2 & E2 <= 0));
        sign_E2(sign_E2 ~= 0) = - sign_E2(sign_E2 ~= 0);
     
        F_a1 = atan(sign_A1 * pi/2 .* sqrt(pi/lambda * r_k * (abs(1./cos(A1))-1)))/pi;
        F_a2 = atan(sign_A2 * pi/2 .* sqrt(pi/lambda * r_k * (abs(1./cos(A2))-1)))/pi;
        F_e1 = atan(sign_E1 * pi/2 .* sqrt(pi/lambda * r_k * (abs(1./cos(E1))-1)))/pi;
        F_e2 = atan(sign_E2 * pi/2 .* sqrt(pi/lambda * r_k * (abs(1./cos(E2))-1)))/pi;
        L_dB(index_nsb) = L_dB(index_nsb)-20 * log10(1-(F_a1+F_a2).*(F_e1 + F_e2));
        end
        %L_dBk(index) = L_dBk(index) + L; 
        %Num_L = Num_L + numel(L);


%         if abs(phi_AOA(i)-phi(k))<x(k) && gap_az(theta_ZOA(i)-theta(k))<y(k)
%             A1=phi_AOA(i)-(phi(k)+x(k)/2);
%             A2=phi_AOA(i)-(phi(k)-x(k)/2);
%             Z1=theta_ZOA(i)-(theta(k)+y(k)/2);
%             Z2=theta_ZOA(i)-(theta(k)-y(k)/2);
%             if theta_ZOA(i)-theta(k)<=-y(k)/2 && theta_ZOA(i)-theta(k)>-y(k) && phi_AOA(i)-phi(k)<=x(k) && phi_AOA(i)-phi(k)>x(k)/2
%                 F_A1=atan(-pi/2*sqrt(pi./lambda*r*(1/cos(A1)-1)))/pi;
%                 F_A2=atan(pi/2*sqrt(pi./lambda*r*(1/cos(A2)-1)))/pi;
%                 F_Z1=atan(pi/2*sqrt(pi./lambda*r*(1/cos(Z1)-1)))/pi;
%                 F_Z2=atan(-pi/2*sqrt(pi./lambda*r*(1/cos(Z2)-1)))/pi;
%             end
%             
%             if theta_ZOA(i)-theta(k)<=y(k)/2 && theta_ZOA(i)-theta(k)>-y(k)/2 && phi_AOA(i)-phi(k)<=x(k) && phi_AOA(i)-phi(k)>x(k)/2
%                 F_A1=atan(-pi/2*sqrt(pi./lambda*r*(1/cos(A1)-1)))/pi;
%                 F_A2=atan(pi/2*sqrt(pi./lambda*r*(1/cos(A2)-1)))/pi;
%                 F_Z1=atan(pi/2*sqrt(pi./lambda*r*(1/cos(Z1)-1)))/pi;
%                 F_Z2=atan(pi/2*sqrt(pi./lambda*r*(1/cos(Z2)-1)))/pi;
%             end
%             
%             if theta_ZOA(i)-theta(k)<=y(k) && theta_ZOA(i)-theta(k)>y(k)/2 && phi_AOA(i)-phi(k)<=x(k) && phi_AOA(i)-phi(k)>x(k)/2
%                 F_A1=atan(-pi/2*sqrt(pi./lambda*r*(1/cos(A1)-1)))/pi;
%                 F_A2=atan(pi/2*sqrt(pi./lambda*r*(1/cos(A2)-1)))/pi;
%                 F_Z1=atan(-pi/2*sqrt(pi./lambda*r*(1/cos(Z1)-1)))/pi;
%                 F_Z2=atan(pi/2*sqrt(pi./lambda*r*(1/cos(Z2)-1)))/pi;
%             end
%             
%             if theta_ZOA(i)-theta(k)<=-y(k)/2 && theta_ZOA(i)-theta(k)>-y(k) && phi_AOA(i)-phi(k)<=x(k)/2 && phi_AOA(i)-phi(k)>-x(k)/2
%                 F_A1=atan(pi/2*sqrt(pi./lambda*r*(1/cos(A1)-1)))/pi;
%                 F_A2=atan(pi/2*sqrt(pi./lambda*r*(1/cos(A2)-1)))/pi;
%                 F_Z1=atan(pi/2*sqrt(pi./lambda*r*(1/cos(Z1)-1)))/pi;
%                 F_Z2=atan(-pi/2*sqrt(pi./lambda*r*(1/cos(Z2)-1)))/pi;
%             end
%             
%             if theta_ZOA(i)-theta(k)<=y(k)/2 && theta_ZOA(i)-theta(k)>-y(k)/2 && phi_AOA(i)-phi(k)<=x(k)/2 && phi_AOA(i)-phi(k)>-x(k)/2
%                 F_A1=atan(pi/2*sqrt(pi./lambda*r*(1/cos(A1)-1)))/pi;
%                 F_A2=atan(pi/2*sqrt(pi./lambda*r*(1/cos(A2)-1)))/pi;
%                 F_Z1=atan(pi/2*sqrt(pi./lambda*r*(1/cos(Z1)-1)))/pi;
%                 F_Z2=atan(pi/2*sqrt(pi./lambda*r*(1/cos(Z2)-1)))/pi;
%             end
%             
%             if theta_ZOA(i)-theta(k)<=y(k) && theta_ZOA(i)-theta(k)>y(k)/2 && phi_AOA(i)-phi(k)<=x(k)/2 && phi_AOA(i)-phi(k)>-x(k)/2
%                 F_A1=atan(pi/2*sqrt(pi./lambda*r*(1/cos(A1)-1)))/pi;
%                 F_A2=atan(pi/2*sqrt(pi./lambda*r*(1/cos(A2)-1)))/pi;
%                 F_Z1=atan(-pi/2*sqrt(pi./lambda*r*(1/cos(Z1)-1)))/pi;
%                 F_Z2=atan(pi/2*sqrt(pi./lambda*r*(1/cos(Z2)-1)))/pi;
%             end
%             
%             if theta_ZOA(i)-theta(k)<=-y(k)/2 && theta_ZOA(i)-theta(k)>-y(k) && phi_AOA(i)-phi(k)<=-x(k)/2 && phi_AOA(i)-phi(k)>-x(k)
%                 F_A1=atan(pi/2*sqrt(pi./lambda*r*(1/cos(A1)-1)))/pi;
%                 F_A2=atan(-pi/2*sqrt(pi./lambda*r*(1/cos(A2)-1)))/pi;
%                 F_Z1=atan(pi/2*sqrt(pi./lambda*r*(1/cos(Z1)-1)))/pi;
%                 F_Z2=atan(-pi/2*sqrt(pi./lambda*r*(1/cos(Z2)-1)))/pi;
%             end
%             
%             if theta_ZOA(i)-theta(k)<=y(k)/2 && theta_ZOA(i)-theta(k)>-y(k)/2 && phi_AOA(i)-phi(k)<=-x(k)/2 && phi_AOA(i)-phi(k)>-x(k)
%                 F_A1=atan(pi/2*sqrt(pi./lambda*r*(1/cos(A1)-1)))/pi;
%                 F_A2=atan(-pi/2*sqrt(pi./lambda*r*(1/cos(A2)-1)))/pi;
%                 F_Z1=atan(pi/2*sqrt(pi./lambda*r*(1/cos(Z1)-1)))/pi;
%                 F_Z2=atan(pi/2*sqrt(pi./lambda*r*(1/cos(Z2)-1)))/pi;
%             end
%             
%             if theta_ZOA(i)-theta(k)<=y(k) && theta_ZOA(i)-theta(k)>y(k)/2 && phi_AOA(i)-phi(k)<=-x(k)/2 && phi_AOA(i)-phi(k)>-x(k)
%                 F_A1=atan(pi/2*sqrt(pi./lambda*r*(1/cos(A1)-1)))/pi;
%                 F_A2=atan(-pi/2*sqrt(pi./lambda*r*(1/cos(A2)-1)))/pi;
%                 F_Z1=atan(-pi/2*sqrt(pi./lambda*r*(1/cos(Z1)-1)))/pi;
%                 F_Z2=atan(pi/2*sqrt(pi./lambda*r*(1/cos(Z2)-1)))/pi;
%             end
%             L_dBk=-20*log10(1-(F_A1+F_A2).*(F_Z1+F_Z2));
%         else
%             L_dBk=0;
%         end
        %L_dB(i)=L_dB(i)+L_dBk;
    end
end

L = L_sb+L_dB;
loss = sum(L);
end

function gap = gap_az(az1, az2)
    if abs(az1-az2)<pi
        gap = abs(az1-az2);
    else
        gap = 2*pi - abs(az1-az2);
    end
end