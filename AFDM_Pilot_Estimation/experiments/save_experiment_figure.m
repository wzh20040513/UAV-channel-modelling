function save_experiment_figure(fileName)
root = fileparts(fileparts(mfilename('fullpath')));
resultDir = fullfile(root, 'results');
if ~exist(resultDir, 'dir'), mkdir(resultDir); end
exportgraphics(gcf, fullfile(resultDir, fileName), 'Resolution', 180);
end
