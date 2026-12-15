function doc_screenshots()
%DOC_SCREENSHOTS  Screenshots of the Simscape model for docs/simulation_components_he.docx.
%
%   Run in MATLAB (with Simscape Electrical) from the repository folder:
%       setup_powergrid; doc_screenshots
%   It writes PNG files to docs/figures/ (about 5-15 minutes):
%     ss_full_model.png      whole model on the map of Israel
%     ss_region_model.png    northern part, every block visible (breakers on all lines)
%     ss_dist_model.png      the same part with the distribution network of HAIFA
%     ss_bus_voltage.png     phase voltages of a bus in the simulation (scope view)
%     ss_results_map.png     results map (plot_ee_map) at the end of the run
%     ss_lv_voltages.png     low-voltage voltages (plot_lv_voltages)
%   Then commit and push docs/figures (GitHub Desktop) - the pictures are put
%   into the Word document.
%
%   The models are built with the DEFAULT parameters: models/grid_settings.json is
%   set aside while the script runs and put back afterwards (also on error).
root = fileparts(fileparts(mfilename('fullpath')));
out = fullfile(root, 'docs', 'figures');
if ~exist(out, 'dir'), mkdir(out); end
f = grid_settings('file');
bak = '';
if exist(f, 'file'), bak = fileread(f); delete(f); end
restore = onCleanup(@() put_back(f, bak));
if isappdata(0, 'grid_settings_nodist'), rmappdata(0, 'grid_settings_nodist'); end
done = {};

% 1. whole model on the map
step('ss_full_model.png', @() shot(build_ee_grid_model('name', 'Doc_Full'), 'ss_full_model.png'));

% 2. northern region, every block
region = {'HAD400', 'HAG400', 'TAV400', 'HAD161', 'HAG161', 'TAV161', 'HAIFA', 'GALIL', 'AFULA', 'NETANYA'};
step('ss_region_model.png', @() shot(build_ee_grid_model('name', 'Doc_Region', 'buses', region, ...
    'breakers', 'all', 'measure', 'all', 'map', false), 'ss_region_model.png'));

% 3. simulation of the region: bus voltage and results map
step('ss_bus_voltage.png', @() sim_region());

% 4. distribution network of HAIFA
step('ss_dist_model.png', @() dist_model());

close_system('Doc_Full', 0); close_system('Doc_Region', 0); close_system('Doc_Dist', 0);
fprintf('\nWritten to %s:\n  %s\n', out, strjoin(done, '\n  '));
fprintf('Commit and push docs/figures so the pictures can be put into the document.\n');

    function step(name, fn)
        fprintf('--- %s\n', name);
        try
            fn();
        catch err
            fprintf(2, '  %s failed: %s\n', name, err.message);
        end
    end
    function shot(mdl, name)
        set_param(mdl, 'ZoomFactor', 'FitSystem');
        print(['-s' mdl], '-dpng', '-r200', fullfile(out, name));
        done{end+1} = name;
    end
    function save_fig(fig, name)
        drawnow;
        exportgraphics(fig, fullfile(out, name), 'Resolution', 200);
        done{end+1} = name;
        close(fig);
    end
    function sim_region()
        so = sim('Doc_Region', 'StopTime', '0.2');
        v = so.get('V_HAIFA');
        fig = figure('Color', 'w', 'Position', [100 100 900 420]);
        plot(v.time*1e3, squeeze(v.signals.values), 'LineWidth', 1.1);
        grid on; xlabel('Time [ms]'); ylabel('Phase voltage [pu]');
        legend({'a', 'b', 'c'}, 'Location', 'southeast');
        title('HAIFA 161 kV - phase voltages (To Workspace V\_HAIFA)');
        save_fig(fig, 'ss_bus_voltage.png');
        save_fig(plot_ee_map(so), 'ss_results_map.png');
    end
    function dist_model()
        S = grid_settings('load');
        S.dist = struct('station', 'HAIFA', 'enabled', true);
        grid_settings('save', S);
        nm = gp_dist_names('HAIFA', 3);
        mdl = build_ee_grid_model('name', 'Doc_Dist', 'buses', [region, nm.buses], ...
            'measure', 'all', 'map', false);
        shot(mdl, 'ss_dist_model.png');
        so = sim(mdl, 'StopTime', '0.2');
        save_fig(plot_lv_voltages(so), 'ss_lv_voltages.png');
    end
end

function put_back(f, bak)
if exist(f, 'file'), delete(f); end
if ~isempty(bak)
    fid = fopen(f, 'w'); fwrite(fid, unicode2native(bak, 'UTF-8')); fclose(fid);
end
end
