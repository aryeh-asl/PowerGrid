function f = ee_vscale(mdl, bus, kv)
%EE_VSCALE  Factor that turns a logged bus voltage V_<bus> into pu.
%   Models built with 'units','pu' (default) log pu already -> 1.  Models
%   built with 'units','kV' log the instantaneous phase voltage in kV ->
%   1/(kv*sqrt(2/3)).  Reads the Gain of block <mdl>/Vpu_<bus>.
f = 1;
try
    if bdIsLoaded(mdl) && strcmp(strtrim(get_param([mdl '/Vpu_' bus], 'Gain')), '1e-3')
        f = 1/(kv*sqrt(2/3));
    end
catch
end
end
