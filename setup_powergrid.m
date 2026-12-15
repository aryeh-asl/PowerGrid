function setup_powergrid()
%SETUP_POWERGRID  Add the PowerGrid toolbox folders to the MATLAB path.
%   Run once per MATLAB session (or add to startup.m):
%       >> setup_powergrid
root = fileparts(mfilename('fullpath'));
addpath(root, fullfile(root,'data'), fullfile(root,'lib'), fullfile(root,'simscape'), fullfile(root,'simulink'), fullfile(root,'models'), ...
        fullfile(root,'tests'), fullfile(root,'tools'));
fprintf('PowerGrid (Israel grid model) ready. Try:  main_demo\n');
end
