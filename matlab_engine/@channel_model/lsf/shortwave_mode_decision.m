function TransMode = shortwave_mode_decision(fc, hr, ht, Dn)
%SHORTWAVE_MODE_DECISION 此处显示有关此函数的摘要
    Re = 6371.393 * 1e3; % 地球半径 TODO 统一
    hi = 50 *1e3; % 电离层ionosphere高度    
    Zm = 150*1e3; % 电离层底部到最大电子浓度位置的高度 the height from the bottom of the ionosphere to the maximum electron concentration position
    b = Zm/(Re+hi);
    
    Nmax = 4e11; % the maximum ionization concentration 最大电离浓度
    fb = sqrt(80*Nmax);
    a = fc/fb;
    
    Theta0 = pi/3; % 类似于发射角，用户设定的 TODO

    %% Max Distance of Groundwave
    D_direct = 7 * (sqrt(hr)+sqrt(ht)) * 1e3;
    D_surface = 80 * fc^(-1/3) * 1e3;
    D_G = max(D_direct, D_surface);

    %% Min Distance of Skywave
    D1 = a*b*Re*sin(Theta0)*log((a+cos(Theta0)-a*b*sin(Theta0)^2)/(a-+cos(Theta0)-a*b*sin(Theta0)^2));
    D2 = 2*Re*(cot(Theta0)-sqrt(cot(Theta0)^2-(2*hi/Re)));
    D_S = D1+D2;

    %% Mode Selection
    for i=1:length(Dn)
        if Dn(i) < D_G
            TransMode = 'Groundwave';
        elseif Dn(i) > D_S
            TransMode = 'Long-distance Skywave';
        else
            TransMode = 'NVIS';
        end
    end    
end

