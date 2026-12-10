function out = freq_sim(FP, varargin)
%FREQ_SIM  Simulate the 3-area frequency model (reference implementation).
%
%   out = FREQ_SIM(FP)                       % FP from FREQ_PARAMS
%   out = FREQ_SIM(FP, 'Pbess_MW', [0 500 0], 'dP_MW', [0 0 1000])
%   Name/value pairs override FP fields.  Same equations as the Simulink
%   model built by BUILD_FREQUENCY_MODEL - use it to cross-check, or
%   without Simulink (also runs in GNU Octave).
%
%   Per area i (per unit on Sb, frequency deviation w_i in pu of f0):
%     2H_i dw_i/dt = Pm_i + Pb_i - dPL_i - D_i w_i - Ptie_i
%     Tg dxg_i/dt  = -xg_i + u_i - Kgov_i w_i         (governor)
%     Tt dPm_i/dt  = -Pm_i + xg_i,  Pm_i <= Rmax_i     (turbine, reserve)
%     Tb dPb_i/dt  = -Pb_i + sat(-Kb_i w_i, +-Pbmax_i) (battery FFR)
%     du_i/dt      = -Ki (Ptie_i + B_i w_i)            (AGC, B_i = D_i+Kgov_i)
%     dP_ij/dt     = 2 pi f0 T_ij (w_i - w_j)          (tie lines)
%
%   out.t, out.f_Hz (n x 3), out.ptie_MW (n x 3: N-C, C-S, N-S),
%   out.pb_MW, out.pm_MW, out.nadir_Hz, out.rocof_Hz_s, out.f_ss_Hz
for k = 1:2:numel(varargin), FP.(varargin{k}) = varargin{k+1}; end
dt = 0.005; n = round(FP.t_end/dt) + 1;
t = (0:n-1)'*dt;
Sb = FP.Sb_MW; w0 = 2*pi*FP.f0;
M = 2*FP.H(:); D = FP.D(:); K = FP.Kgov(:); B = D + K;
Pbmax = FP.Pbess_MW(:)/Sb; Kb = Pbmax / (FP.bess_full_Hz/FP.f0);
T = [FP.T12 FP.T23 FP.T13];
x = zeros(18,1);   % [w(3) xg(3) Pm(3) Pb(3) u(3) P12 P23 P13]
X = zeros(n, 18);
for k = 1:n
    X(k,:) = x';
    % RK4
    k1 = rhs(t(k), x); k2 = rhs(t(k)+dt/2, x+dt/2*k1);
    k3 = rhs(t(k)+dt/2, x+dt/2*k2); k4 = rhs(t(k)+dt, x+dt*k3);
    x = x + dt/6*(k1 + 2*k2 + 2*k3 + k4);
    x(7:9) = min(x(7:9), FP.Rmax(:));           % reserve limit
end
out.t = t;
out.f_Hz = FP.f0 * (1 + X(:,1:3));
out.ptie_MW = X(:,16:18) * Sb;
out.pb_MW = X(:,10:12) * Sb;
out.pm_MW = X(:,7:9) * Sb;
fc = FP.f0 * (1 + X(:,1:3)) ;
fs = (fc * (M .* 1)) / sum(M);                  % centre-of-inertia frequency
out.f_coi_Hz = fs;
out.nadir_Hz = min(fs);
i0 = find(t >= FP.t_dist + 0.05, 1); i1 = find(t >= FP.t_dist + 0.55, 1);
out.rocof_Hz_s = (fs(i1) - fs(i0)) / (t(i1) - t(i0));
out.f_ss_Hz = fs(end);

    function dx = rhs(tt, x)
        w = x(1:3); xg = x(4:6); Pm = x(7:9); Pb = x(10:12); u = x(13:15); P = x(16:18);
        dPL = (tt >= FP.t_dist) * FP.dP_MW(:) / Sb;
        Ptie = [P(1) + P(3); -P(1) + P(2); -P(2) - P(3)];   % export of each area
        dw = (Pm + Pb - dPL - D.*w - Ptie) ./ M;
        dxg = (-xg + u - K.*w) / FP.Tg;
        dPm = (-Pm + xg) / FP.Tt;
        dPm(Pm >= FP.Rmax(:) & dPm > 0) = 0;
        dPb = (-Pb + max(min(-Kb.*w, Pbmax), -Pbmax)) / FP.Tb;
        du = -FP.Ki * (Ptie + B.*w);
        dP = w0 * T(:) .* [w(1)-w(2); w(2)-w(3); w(1)-w(3)];
        dx = [dw; dxg; dPm; dPb; du; dP];
    end
end
