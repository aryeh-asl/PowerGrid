function h = plot_dispatch(R, d)
%PLOT_DISPATCH  Hourly generation mix, storage and prices for one OPF day.
%   PLOT_DISPATCH(R, d)
if nargin < 2, d = 1; end
D = R.day(d); net = R.net;
gen = net.gen([net.gen.inservice]);
fuels = {'coal','gas','gas_peaker','solar','wind'};
cols = [0.3 0.3 0.3; 0.55 0.7 0.9; 0.9 0.5 0.4; 1.0 0.8 0.1; 0.4 0.75 0.4];
P = zeros(numel(fuels), 24);
for k = 1:numel(fuels), P(k,:) = sum(D.pg(strcmp({gen.fuel}, fuels{k}), :), 1); end
dis = sum(D.dis, 1); ch = sum(D.ch, 1);
h = figure('Name', sprintf('Dispatch - %s', D.season), 'Color', 'w');
subplot(3,1,[1 2]); hold on; box on;
ar = area(0:23, [P; dis]');
for k = 1:numel(fuels), set(ar(k), 'FaceColor', cols(k,:)); end
set(ar(end), 'FaceColor', [0.7 0.3 0.8]);
bar(0:23, -ch, 1, 'FaceColor', [0.7 0.3 0.8], 'EdgeColor', 'none');
plot(0:23, sum(D.load,1), 'k-', 'LineWidth', 2);
legend([fuels {'storage discharge'}, {'storage charge'}, {'demand'}], ...
       'Location', 'northwest', 'Interpreter', 'none');
ylabel('MW'); xlim([0 23]);
title(sprintf('%s - %s day: cost %.1f M$, RES %.0f%%, curtailed %.0f MWh, shed %.0f MWh', ...
    net.name, D.season, D.cost/1e6, 100*D.res_share, D.curtail_mwh, D.shed_mwh), 'Interpreter', 'none');
subplot(3,1,3); hold on; box on;
plot(0:23, D.lmp', 'Color', [0.6 0.6 0.6]);
plot(0:23, mean(D.lmp,1), 'k-', 'LineWidth', 2);
ylabel('LMP $/MWh'); xlabel('hour'); xlim([0 23]);
end
