function f = hvdc_line_loss(T, length_km, p_mw)
%HVDC_LINE_LOSS  Bipole line losses as a fraction of transmitted power.
if p_mw <= 0, f = 0; return; end
i_ka = p_mw / (2*T.v_kv);
f = 2 * i_ka^2 * T.r_ohm_km * length_km / p_mw;
end
