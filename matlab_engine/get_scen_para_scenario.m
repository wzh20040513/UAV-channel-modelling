function scen_para = get_scen_para_scenario(app, scenario)
%GET_SCEN_PARA_SCENARIO 此处显示有关此函数的摘要
if strcmp(app.Model_Selection.Value, '6GPCS')
    conf_filename = strcat('scen_',scenario,'.conf');
else
    %{'6GPCS', '3GPP TR 38.901', 'IMT2020', '3GPP TR 36.777', '3GPP TR 38.811'};
    conf_filename = strcat('scen_',scenario,'_3GPP.conf');
end
% 获取当前文件夹路径
currentFolder = fileparts(mfilename('fullpath'));
% 构建配置文件的完整路径，假设配置文件名为 'LoS.conf'
configFilePath = fullfile(currentFolder, 'GUI','config', conf_filename);
% 如果 'LoS.conf' 文件不存在，则尝试读取 'NLoS.conf'
if ~exist(configFilePath, 'file')
    configFilePath = conf_filename;
end

[scen_para, ~] = mf.read_scen_para(configFilePath);
end

