function d = bus_distance_km(net, a, b)
%BUS_DISTANCE_KM  Great-circle distance between two buses [km].
A = net.bus(bus_idx(net, a)); B = net.bus(bus_idx(net, b));
p1 = A.lat*pi/180; p2 = B.lat*pi/180; dl = (B.lon - A.lon)*pi/180;
h = sin((p2-p1)/2)^2 + cos(p1)*cos(p2)*sin(dl/2)^2;
d = 2*6371*asin(sqrt(h));
end
