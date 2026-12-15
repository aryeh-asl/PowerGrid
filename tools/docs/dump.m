W=[getenv('DOCWORK') '/']; cd(getenv('DOCROOT')); setup_powergrid;
IsraelGrid_params;
fid = fopen([W 'buses.csv'],'w');
for i=1:numel(GP.bus)
 fprintf(fid,'%s,%g,%.1f,%.1f,%.0f,%.1f,%.1f,%.1f,%d,%.4f,%.2f,%.4f,%.2f,%.0f\n',GP.bus{i},GP.kv(i),GP.Pload_MW(i),GP.Qload_MVAr(i),GP.shunt_MVAr(i),GP.Pgen_MW(i),GP.Pres_MW(i),GP.Pstor_MW(i),GP.has_src(i),GP.V_pu(i),GP.Ang_deg(i),GP.Esrc_pu(i),GP.Esrc_deg(i),GP.Ssc_MVA(i));
end
fclose(fid);
printf('conv %d loss %.1f slack %.1f nb %d nl %d\n',GP.converged,GP.losses_MW,GP.Psrc_MW(1),numel(GP.bus),numel(GP.branch));
printf('Vmin %.4f Vmax %.4f\n',min(GP.V_pu),max(GP.V_pu));
net = israel_grid('2025');
fid = fopen([W 'labels.csv'],'w');
for i=1:numel(net.bus), fprintf(fid,'%s|%s|%s|%.3f|%.3f\n',net.bus(i).name,net.bus(i).label,net.bus(i).region,net.bus(i).lat,net.bus(i).lon); end
fclose(fid);
FP = freq_params();
disp(FP)
o = freq_sim(FP);
printf('nadir %.3f rocof %.3f fss %.3f\n',o.nadir_Hz,o.rocof_Hz_s,o.f_ss_Hz);
o2 = freq_sim(FP,'Pbess_MW',[0 500 0]);
printf('with500 nadir %.3f rocof %.3f fss %.3f\n',o2.nadir_Hz,o2.rocof_Hz_s,o2.f_ss_Hz);
