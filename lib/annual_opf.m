function [cost, R] = annual_opf(net, varargin)
%ANNUAL_OPF  Annual production cost from three representative days.
%   [cost, R] = ANNUAL_OPF(net, ...) runs RUN_OPF over summer / winter /
%   spring days (122/121/122 days per year) and returns the annual cost [$].
%   Extra options are passed to RUN_OPF.
R = run_opf(net, 'seasons', {'summer','winter','spring'}, 'weights', [122 121 122], varargin{:});
cost = R.total_cost;
end
