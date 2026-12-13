function nm = gp_dist_names(st, n)
%GP_DIST_NAMES  Bus / branch names of the distribution tree of substation st (n centres).
%   buses:    ST_MV, ST_DC1..n, ST_LV1..n
%   branches: ST_TR (HV/MV), ST_F1..n (feeders), ST_DT1..n (MV/LV)
j = arrayfun(@num2str, 1:n, 'UniformOutput', false);
nm.buses    = [{[st '_MV']}, strcat(st, '_DC', j), strcat(st, '_LV', j)];
nm.branches = [{[st '_TR']}, strcat(st, '_F', j),  strcat(st, '_DT', j)];
end
