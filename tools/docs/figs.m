W=[getenv('DOCWORK') '/']; cd(getenv('DOCROOT')); setup_powergrid; IsraelGrid_params;
S=W;
[la,lo]=gp_coords(GP);
f=figure('visible','off','position',[0 0 700 1100]); hold on;
for k=1:numel(GP.branch)
  a=GP.from(k); b=GP.to(k);
  if GP.is_trafo(k), c=[0.2 0.6 0.2]; lw=3; ls='-';
  elseif GP.kv(a)>=300, c=[0.85 0.1 0.1]; lw=2.5; ls='-';
  else c=[0.1 0.3 0.85]; lw=1.3; ls='-'; end
  plot([lo(a) lo(b)],[la(a) la(b)],'color',c,'linewidth',lw,'linestyle',ls);
end
for i=1:numel(GP.bus)
  if GP.kv(i)>=300, mk='s'; mc=[0.85 0.1 0.1]; ms=9; else mk='o'; mc=[0.1 0.3 0.85]; ms=6; end
  if GP.has_src(i), fc=[1 0.8 0]; else fc='w'; end
  plot(lo(i),la(i),mk,'markersize',ms,'markeredgecolor',mc,'markerfacecolor',fc,'linewidth',1.5);
  dy=0; dx=0; ha='left';
  switch GP.bus{i}
    case 'TLV', dx=-0.06; ha='right'; dy=0.02;
    case 'PETAH', dy=-0.05; dx=-0.02;
    case 'KES161', dy=0.035;
    case 'KES400', dy=0.085; dx=0.03; ha='L';
    case 'HERZLIYA', dx=-0.06; ha='right';
    case 'GEZ161', dy=-0.06; dx=0.0;
    case 'REHOVOT', dx=-0.06; ha='right'; dy=0.03;
    case 'MODIIN', dy=0.04;
    case 'HAG161', dy=-0.05;
    case 'TAV400', dy=0.06;
    case 'TZF400', dy=-0.05;
    case 'GEZ400', dy=-0.045;
    case 'TZF161', dy=0.03;
    case 'BSHEMESH', dy=-0.04;
    case 'RUT161', dy=0.03;
  end
  if GP.kv(i)>=300
    if strcmp(ha,'left'), ha='right'; dx=dx-0.03; end
    if strcmp(ha,'L'), ha='left'; end
    text(lo(i)+dx,la(i)+dy,GP.bus{i},'fontsize',8,'horizontalalignment',ha,'color',[0.6 0 0],'fontweight','bold');
  else
    if strcmp(ha,'left'), dx=dx+0.03; end
    text(lo(i)+dx,la(i)+dy,GP.bus{i},'fontsize',7,'horizontalalignment',ha,'color',[0 0 0.5]); end
end
axis equal; xlim([34.2 35.9]); ylim([29.4 33.2]); grid on; box on;
xlabel('Longitude [deg E]'); ylabel('Latitude [deg N]');
h1=plot(nan,nan,'color',[0.85 0.1 0.1],'linewidth',2.5); h2=plot(nan,nan,'color',[0.1 0.3 0.85],'linewidth',1.3);
h3=plot(nan,nan,'color',[0.2 0.6 0.2],'linewidth',3); h4=plot(nan,nan,'o','markerfacecolor',[1 0.8 0],'markeredgecolor','k');
legend([h1 h2 h3 h4],{'400 kV line','161 kV line','400/161 kV transformer','bus with source block'},'location','northwest');
title('IsraelGrid model: 40 buses, 52 lines, 9 transformers');
print(f,[S 'fig_network.png'],'-dpng','-r150'); close(f);
FP=freq_params(); o=freq_sim(FP); o2=freq_sim(FP,'Pbess_MW',[0 500 0]);
f=figure('visible','off','position',[0 0 1000 620]);
subplot(2,1,1); hold on;
plot(o.t,o.f_Hz(:,1),'r','linewidth',1.2); plot(o.t,o.f_Hz(:,2),'b','linewidth',1.2); plot(o.t,o.f_Hz(:,3),'color',[0 0.6 0],'linewidth',1.2);
plot(o.t,o.f_coi_Hz,'k','linewidth',2); plot(o2.t,o2.f_coi_Hz,'k--','linewidth',2);
grid on; xlim([0 60]); ylabel('Frequency [Hz]');
legend({'North','Center','South','COI (base case)','COI, +500 MW BESS in Center'},'location','southeast');
title('Loss of 575 MW at Orot Rabin (North) at t = 1 s');
subplot(2,1,2); hold on;
plot(o.t,o.ptie_MW(:,1),'m','linewidth',1.2); plot(o.t,o.ptie_MW(:,2),'c','linewidth',1.2);
plot(o.t,sum(o.pm_MW,2),'k','linewidth',1.5);
grid on; xlim([0 60]); xlabel('Time [s]'); ylabel('Power [MW]');
legend({'Tie N-C','Tie C-S','Governor response (sum)'},'location','east');
print(f,[S 'fig_freq.png'],'-dpng','-r150'); close(f);
