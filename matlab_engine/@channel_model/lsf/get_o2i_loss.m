function [o2i_loss, d_3d_in] = get_o2i_loss( channel_model, method, pos_rx, pos_tx, SC_lambda, max_indoor_dist )
%GET_O2I_LOSS Generates the outdoor-to-indoor penetration loss for the 3GPP 38.901 model
%
% Calling object:
%   Single object
%
% Description:
%   This method generates the outdoor-to-indoor (O2I) penetration loss in [dB] for the 3GPP 38.901
%   channel model. The O2I-loss is specific for each terminal. In other words, if a MT is served by
%   several BSs, the same O2I-loss applies for each BSs. The values therefore need to be generated
%   before any other LSF or SSF parameters are generated. The automatic channel generation in
%   'qd_layout.get_channels' will call all functions in the correct order. For details see: 3GPP TR
%   38.901 v14.1.0, Sec. 7.4.3, Page 27.
%   The method generates the O2I-loss and indoor 3D distance as specified by 3GPP. The values are
%   then stored with the tracks in 'qd_layout.rx_track.par.o2i_loss' and
%   'qd_layout.rx_track.par.o2i_d3din'. These two variables are then read again by 'qd_builder.get_pl'
%   and applied to the path-loss in the specific scenario.
%
% Input:
%   low_loss_fraction
%   3GPP TR 38.901 specifies two different formulas for the O2I-loss, one for high-loss (e.g. IRR
%   glass and concrete) and one for low-loss (standard multi-pane glass). The variable
%   'low_loss_fraction' determines the likelihood of the low-loss model. Values must be between 0
%   (high-loss only) and 1 (low-loss only). Default-value is 0.5.
%
%   SC_lambda
%   Random variables for the 'low_loss_fraction' are spatially consistent. 'SC_lambda' describes
%   the decorrelation distance of the random generator. Default: 50 m.
%
%   max_indoor_dist
%   The maximum indoor distance between the building wall and the UE. Default is 25 m.
%
% Output:
%   o2i_loss_dB
%   A cell array containing the results for each MT. These values are identical to the ones stored
%   in 'qd_layout.rx_track.par.o2i_loss'. Each cell contains an array of values, where the dimensions
%   correspond to: [ BS, Segment, Frequency ]. For outdoor-scenarios, an empty array is returned.

% Fraction of the MTs with low-loss
if ~exist( 'method', 'var' ) || isempty( method )
    error('channel_model:get_o2i_loss','O2I loss method is not definded.');
end

% Spatial consistency variable
if ~exist( 'SC_lambda', 'var' ) || isempty( SC_lambda )
    SC_lambda = 50;
end

% Spatial consistency variable
if ~exist( 'max_indoor_dist', 'var' ) || isempty( max_indoor_dist )
    max_indoor_dist = 25;
end

% Parse some often used variables
no_tx   = 1;
no_freq = numel( channel_model.sim_params.carrier_frequency );
f_GHz   = channel_model.sim_params.carrier_frequency / 1e9;
o_tx    = ones(no_tx,1);
o_frq   = ones(1,no_freq);

% Get the mateial-specific losses
% See. TR 38.901 v14.1.0, Page 28, Table 7.4.3-1: Material penetration losses
% Same values apply for mmMAGIC model
L_glass    =  2    + 0.2  * f_GHz;
L_IRglass  = 23    + 0.3  * f_GHz;
L_concrete =  5    + 4    * f_GHz;

% Get the loss through external wall in [dB]
% See. TR 38.901 v14.1.0, Page 28, Table 7.4.3-2: O2I building penetration loss model
% Same values apply for mmMAGIC model
PL_tw_low  = 5 - 10*log10( 0.3 * 10.^( -L_glass/10 ) + 0.7 * 10.^( -L_concrete/10 ) );
PL_tw_high = 5 - 10*log10( 0.7 * 10.^( -L_IRglass/10 ) + 0.3 * 10.^( -L_concrete/10 ) );

% Parse the positions
% pos 为 pos_rx
pos = pos_rx;
no_seg = size( pos, 2 );

% Assign wall penetration loss
PL_tw = zeros( no_tx, no_seg, no_freq );
for f = 1 : no_freq
    if f_GHz(f) > 6
        for t = 1 : no_tx
            PL_tw( t,1,f ) = PL_tw_high(1,f);      % High loss
        end
    else
        for t = 1 : no_tx
            PL_tw( t,1,f )  = PL_tw_low(1,f);       % Low loss
        end
    end
end

% 3GPP generates "d_2d_in" by drawing two random variables and using the minimum. However,
% this is incompatible with spatial consistency. Therefore, we get only one, spatially
% consistent random variable (unifor distribution) and transform it into the desired
% distribution.

% Generate spatially correlated uniform random variable for the "d_2d_in"
if SC_lambda == 0
    randC = rand( 1, no_seg );
else
    randC = qd_sos.rand( SC_lambda , pos );
end

% Transform into target distribution
val = 0:0.1:1;  % Samples of the cdf
cdf = [ 0, 0.193, 0.36, 0.514, 0.642, 0.749, 0.84, 0.911, 0.962, 0.991, 1 ];  % Probabilities

% Calculate the total 2D and 3D distances
d_3d  = zeros( no_tx, no_seg );    % 3D distance
d_2d  = zeros( no_tx, no_seg );    % 2D distance
theta = zeros( no_tx, no_seg );    % Elevation angle
for t = 1 : no_tx
    % Vector pointing from the BS to the MT
    pos_tmp = pos - pos_tx(:,:,t);
    d_3d(t,:)  = sqrt(sum( abs( pos_tmp ).^2,1 ));
    d_2d(t,:)  = sqrt(sum( abs( pos_tmp(1:2,:) ).^2,1 ));
    theta(t,:) = atand( pos_tmp(3,:) ./ d_2d(t,:) );
end

% Use interpolation to get the desired variables
d_2d_in = mf.interp( cdf, 0, val, randC );

% Duplicate for each transmitter
d_2d_in = o_tx * d_2d_in;

% Scale with the maximum indoor distance
d_2d_in = d_2d_in * max_indoor_dist;

% Indoor distance cannot larger than outdoor distance
d_2d_in( d_2d_in > d_2d ) = d_2d( d_2d_in > d_2d );

% Calculate the indor 3D distance
d_3d_in = d_3d .* (1 - (d_2d - d_2d_in) ./ d_2d);
d_3d_in( isnan( d_3d_in ) ) = inf;
d_3d_in( d_3d_in > d_3d ) = d_3d( d_3d_in > d_3d );

switch method
    case '3GPP_38.901'
        % Generate indoor loss in [dB]
        PL_in = 0.5 * d_2d_in;

    case 'mmMAGIC'
        % mmMAGIC indoor loss model. See H2020-ICT-671650-mmMAGIC/D2.2, Sec. 4.3.1
        
        % Generate spatially correlated uniform random variable for "alpha" (‘indoor loss coefficient’)
        if SC_lambda == 0
            randC = rand( 1, no_seg );
        else
            randC = qd_sos.rand( SC_lambda , pos );
        end
        alpha = 0.5 + randC;
        
        % Generate spatially correlated uniform random variable for "d_room" (‘room size’)
        if SC_lambda == 0
            randC = rand( 1, no_seg );
        else
            randC = qd_sos.rand( SC_lambda , pos );
        end
        d_room = 2 + 2*randC;
        
        % Generate indoor loss in [dB]
        PL_in = alpha(o_tx,:) .* max( d_2d_in - d_room(o_tx,:) , 0 );
        
    otherwise
        error('channel_model:get_o2i_loss','O2I loss method is not definded.');
end

% Copy indoor loss for all vrequencies
PL_in = PL_in( :,:,o_frq );

% Elevation dependency of the penetration loss (only for mmMAGIC model)
switch method
    case 'mmMAGIC'
        PL_el = 20*abs(theta/90);
        PL_el = PL_el(:,:,o_frq);
    otherwise
        PL_el = zeros( no_tx, no_seg, no_freq );
end

% Standard devialtion of the penetration-loss
switch method
    case '3GPP_38.901'
        % Std. of the penetration loss
        % Only for 3GPP TR 38.901 v14.1.0
        sig_P_low  = 4.4 * o_frq;
        sig_P_high = 6.5 * o_frq;
    case 'mmMAGIC'
        % Frequency-dependent loss model
        sig_P_low = 4 + 0.1 * f_GHz;
        sig_P_high = sig_P_low;
end

% Gernate random penetration loss
PL_sf = zeros( no_tx, no_seg, no_freq );

% Apply for each tx
for f = 1 : no_freq    
    if f_GHz(f) > 6
        for t = 1 : no_tx
            PL_sf( t,1,f ) = randC( 1 , 1 )  *  sig_P_high(1,f);
        end
    else
        for t = 1 : no_tx
            PL_sf( t,1,f ) = randC( 1 , 1 )  *  sig_P_low(1,f);
        end
    end
end

% Combine the three componenets
o2i_loss = PL_tw + PL_el + PL_in + PL_sf;

end
