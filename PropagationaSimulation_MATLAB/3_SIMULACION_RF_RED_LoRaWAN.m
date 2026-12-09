clear; 
clear all;
close all;

%% ==================================================
% 1. LEER EXCEL
%% ==================================================
disp("Leyendo archivo...")
T = readtable("PUNTOS_DEC.xlsx");
ID         = string(T.ID);
tipo       = T.Tipo;
lat        = T.Latitud;
lon        = T.Longitud;
z          = T.Altura;
superficie = string(T.Superficie);

% IDs de nodos auxiliares — solo para mapa de cobertura
IDs_aux = ["NP-SW", "NP-NE", "NP-NW", "NP-SE"];

disp("Archivo cargado")

%% ==================================================
% 2. REFERENCIA UTM
%% ==================================================
lat_ref = -4.033502;
lon_ref = -79.202790;
X_ref   = 699525.053;
Y_ref   = 9553949.285;

%% ==================================================
% 3. CONVERSIÓN LAT/LON → CARTESIANAS
%% ==================================================
m_per_deg_lat = 111320;
m_per_deg_lon = 111320 * cosd(lat_ref);
X = X_ref + (lon - lon_ref) * m_per_deg_lon;
Y = Y_ref + (lat - lat_ref) * m_per_deg_lat;
disp("Conversión completada")

%% ==================================================
% 4. SELECCIÓN DE ESCENARIO
%% ==================================================
GW_usar   = ["GW2","GW4"];
Sink_usar = ["NS-2"];

idxGW     = find(tipo==1 & ismember(ID, GW_usar));
idxSink   = find(tipo==2 & ismember(ID, Sink_usar));
idxEnd    = find(tipo==3);
idxIndoor = find(tipo==4);

% Nodos de Prueba — excluye auxiliares
idxPrueba = find(tipo==5 & ~ismember(ID, IDs_aux));

% Nodos auxiliares — solo para mapa de cobertura
idxAux    = find(tipo==5 & ismember(ID, IDs_aux));

nombreEscenario = "ESCENARIO 4 - GW2 Y GW4";
carpeta_fig = "FIGURAS_" + nombreEscenario;
if ~exist(carpeta_fig, 'dir'), mkdir(carpeta_fig); end

disp("Escenario: " + nombreEscenario)

%% ==================================================
% 5. CARGAR STL
%% ==================================================
disp("Cargando STL...")
TR = stlread("CAMPUS_ICP_PERFECTO.stl");
Ve = TR.Points;
disp("STL cargado")

%% ==================================================
% 6. CALCULAR ALTURAS
%% ==================================================
disp("Calculando alturas...")

function Z_out = calcularZ(idxNodos, X, Y, z, superficie, Ve)
    Z_out = zeros(length(idxNodos), 1);
    for i = 1:length(idxNodos)
        idx  = idxNodos(i);
        dist = sqrt((Ve(:,1)-X(idx)).^2 + (Ve(:,2)-Y(idx)).^2);
        [dist_sort, idx_sort] = sort(dist);
        idx_cerca = idx_sort(dist_sort <= 8);
        if isempty(idx_cerca), idx_cerca = idx_sort(1:20); end
        if superficie(idx) == "Terraza"
            z_base = max(Ve(idx_cerca,3));
        elseif superficie(idx) == "Suelo" || superficie(idx) == "Interior_edificio"
            z_base = min(Ve(idx_cerca,3));
        else
            z_base = mean(Ve(idx_cerca,3));
        end
        Z_out(i) = z_base + z(idx);
    end
end

Z_GW   = calcularZ(idxGW,   X, Y, z, superficie, Ve);
Z_Sink = calcularZ(idxSink, X, Y, z, superficie, Ve);
Z_End  = calcularZ(idxEnd,  X, Y, z, superficie, Ve);
if ~isempty(idxIndoor), Z_Indoor = calcularZ(idxIndoor, X, Y, z, superficie, Ve); end
if ~isempty(idxPrueba),   Z_Prueba   = calcularZ(idxPrueba,   X, Y, z, superficie, Ve); end

% Auxiliares — solo para mapa de cobertura
if ~isempty(idxAux), Z_Aux = calcularZ(idxAux, X, Y, z, superficie, Ve); end

disp("Alturas calculadas")

%% ==================================================
% 7. VISOR
%% ==================================================
viewer = siteviewer("SceneModel","CAMPUS_ICP_PERFECTO.stl");
disp("Viewer cargado")

%% ==================================================
% 8. PARÁMETROS RF
%% ==================================================
Pt_dBm = 20;
Pt_W   = 10^((Pt_dBm-30)/10);
freq   = 915e6;
BW     = 125e3;
NF     = 6;
noiseFloor      = -174 + 10*log10(BW) + NF;
sensSink_real   = -137;
sensEnd_real    = -137;
sensIndoor_real = -137;
sensPrueba_real   = -137;
IndoorLoss      = 12;
disp("Parámetros RF cargados")

%% ==================================================
% 9. ANTENAS
%% ==================================================
az_ang = -180:179;
el_ang = -90:90;
[~, EL_g] = meshgrid(az_ang, el_ang);

function ant = makeAntenna(az_ang, el_ang, EL_g, ganancia_dBi)
    patron = ganancia_dBi + 10*log10(cos(EL_g*pi/180).^2 + eps);
    patron(patron < -50) = -50;
    ant = phased.CustomAntennaElement( ...
        'AzimuthAngles',  az_ang, ...
        'ElevationAngles', el_ang, ...
        'MagnitudePattern', patron, ...
        'PhasePattern', zeros(size(patron)));
end

ant_gw     = makeAntenna(az_ang, el_ang, EL_g, 8);
ant_sink   = makeAntenna(az_ang, el_ang, EL_g, 5);
ant_end    = makeAntenna(az_ang, el_ang, EL_g, 3);
ant_indoor = makeAntenna(az_ang, el_ang, EL_g, 3);
disp("Antenas creadas")

%% ==================================================
% 10. GATEWAYS
%% ==================================================
tx = txsite("Name", ID(idxGW)', ...
    "AntennaPosition", [X(idxGW)'; Y(idxGW)'; Z_GW'], ...
    "CoordinateSystem", "cartesian", ...
    "TransmitterFrequency", freq, ...
    "TransmitterPower", Pt_W, ...
    "Antenna", ant_gw);
show(tx)

%% ==================================================
% 11. SINK
%% ==================================================
rxSink = rxsite("Name", ID(idxSink)', ...
   "AntennaPosition", [X(idxSink)'; Y(idxSink)'; Z_Sink'], ...
   "CoordinateSystem", "cartesian", ...
   "Antenna", ant_sink);
show(rxSink)

%% ==================================================
% 12. NODOS FINALES
%% ==================================================
rxEnd = rxsite("Name", ID(idxEnd)', ...
    "AntennaPosition", [X(idxEnd)'; Y(idxEnd)'; Z_End'], ...
    "CoordinateSystem", "cartesian", ...
    "Antenna", ant_end);
show(rxEnd)

%% ==================================================
% 13. NODOS INDOOR
%% ==================================================
if ~isempty(idxIndoor)
    rxIndoor = rxsite("Name", ID(idxIndoor)', ...
        "AntennaPosition", [X(idxIndoor)'; Y(idxIndoor)'; Z_Indoor'], ...
        "CoordinateSystem", "cartesian", ...
        "Antenna", ant_indoor);
    show(rxIndoor)
end

%% ==================================================
% 14. Nodo de Prueba
%% ==================================================
if ~isempty(idxPrueba)
    rxPrueba = rxsite("Name", ID(idxPrueba)', ...
        "AntennaPosition", [X(idxPrueba)'; Y(idxPrueba)'; Z_Prueba'], ...
        "CoordinateSystem", "cartesian", ...
        "Antenna", ant_end);
    show(rxPrueba)
end

%% ==================================================
% 14B. NODOS AUXILIARES (solo para mapa de cobertura)
%% ==================================================
if ~isempty(idxAux)
    rxAux = rxsite("Name", ID(idxAux)', ...
        "AntennaPosition", [X(idxAux)'; Y(idxAux)'; Z_Aux'], ...
        "CoordinateSystem", "cartesian", ...
        "Antenna", ant_end);
    show(rxAux)
end

%% ==================================================
% 15. MODELO RAY TRACING
%% ==================================================
pm = propagationModel("raytracing", ...
    "CoordinateSystem", "cartesian", ...
    "Method", "sbr", ...
    "MaxNumReflections", 4, ...
    "MaxNumDiffractions", 1, ...
    "SurfaceMaterial", "concrete");
disp("Modelo listo")

%% ==================================================
% 16. VISUALIZACIÓN RAY TRACING
%% ==================================================
% disp("Mostrando mejores rayos...")
% 
% function plotMejorRayo(txArr, rxArr, pm)
%     for g = 1:length(txArr)
%         for i = 1:length(rxArr)
%             try
%                r = raytrace(txArr(g), rxArr(i), pm);
%                if ~isempty(r) && ~isempty(r{1})
%                    rays = r{1};
%                    [~,idx] = sort([rays.PathLoss]);
%                    plot(rays(idx(1)))
%                end
%            catch
%            end
%       end
%    end
% end
% 
% plotMejorRayo(tx, rxSink, pm)
% plotMejorRayo(tx, rxEnd,  pm)
% if ~isempty(idxIndoor), plotMejorRayo(tx, rxIndoor, pm); end
% if ~isempty(idxPrueba),   plotMejorRayo(tx, rxPrueba,   pm); end
% disp("Ray tracing terminado")

%% ==================================================
% 17. RSSI
%% ==================================================
disp("Calculando RSSI...")
sigSink_all = sigstrength(rxSink, tx, pm);
sigEnd_all  = sigstrength(rxEnd,  tx, pm);
if ~isempty(idxIndoor), sigIndoor_all = sigstrength(rxIndoor, tx, pm); end
if ~isempty(idxPrueba),   sigPrueba_all   = sigstrength(rxPrueba,   tx, pm); end

% Auxiliares — solo para mapa de cobertura
if ~isempty(idxAux), sigAux_all = sigstrength(rxAux, tx, pm); end

%% ==================================================
% 18. ORIENTACIÓN MATRICES
%% ==================================================
if size(sigSink_all,1)==length(idxGW), sigSink_all = sigSink_all'; end
if size(sigEnd_all, 1)==length(idxGW), sigEnd_all  = sigEnd_all';  end
if ~isempty(idxIndoor) && size(sigIndoor_all,1)==length(idxGW), sigIndoor_all = sigIndoor_all'; end
if ~isempty(idxPrueba)   && size(sigPrueba_all,  1)==length(idxGW), sigPrueba_all   = sigPrueba_all';   end
if ~isempty(idxAux) && size(sigAux_all,1)==length(idxGW), sigAux_all = sigAux_all'; end
%% ==================================================
% 19. MEJOR GATEWAY
%% ==================================================
[sigSink, idxBestGW_sink] = max(sigSink_all, [], 2, 'omitnan');
[sigEnd,  idxBestGW_end]  = max(sigEnd_all,  [], 2, 'omitnan');
if ~isempty(idxIndoor), [sigIndoor, idxBestGW_indoor] = max(sigIndoor_all, [], 2, 'omitnan'); end
if ~isempty(idxPrueba),   [sigPrueba,   idxBestGW_Prueba]   = max(sigPrueba_all,   [], 2, 'omitnan'); end
if ~isempty(idxAux), [sigAux, ~] = max(sigAux_all, [], 2, 'omitnan');
    sigAux_real = sigAux;
end
%% ==================================================
% 20. RSSI REAL
%% ==================================================
sigSink_real = sigSink;
sigEnd_real  = sigEnd;
if ~isempty(idxIndoor), sigIndoor_real = sigIndoor - IndoorLoss; end
if ~isempty(idxPrueba),   sigPrueba_real   = sigPrueba; end

%% ==================================================
% 21. DISTANCIAS
%% ==================================================
distSink = zeros(length(idxSink), 1);
for i = 1:length(idxSink)
    gw = idxGW(idxBestGW_sink(i));
    distSink(i) = sqrt((X(idxSink(i))-X(gw))^2 + (Y(idxSink(i))-Y(gw))^2 + (Z_Sink(i)-Z_GW(idxBestGW_sink(i)))^2);
end

distEnd = zeros(length(idxEnd), 1);
for i = 1:length(idxEnd)
    gw = idxGW(idxBestGW_end(i));
    distEnd(i) = sqrt((X(idxEnd(i))-X(gw))^2 + (Y(idxEnd(i))-Y(gw))^2 + (Z_End(i)-Z_GW(idxBestGW_end(i)))^2);
end

if ~isempty(idxIndoor)
    distIndoor = zeros(length(idxIndoor), 1);
    for i = 1:length(idxIndoor)
        gw = idxGW(idxBestGW_indoor(i));
        distIndoor(i) = sqrt((X(idxIndoor(i))-X(gw))^2 + (Y(idxIndoor(i))-Y(gw))^2 + (Z_Indoor(i)-Z_GW(idxBestGW_indoor(i)))^2);
    end
end

if ~isempty(idxPrueba)
    distPrueba = zeros(length(idxPrueba), 1);
    for i = 1:length(idxPrueba)
        gw = idxGW(idxBestGW_Prueba(i));
        distPrueba(i) = sqrt((X(idxPrueba(i))-X(gw))^2 + (Y(idxPrueba(i))-Y(gw))^2 + (Z_Prueba(i)-Z_GW(idxBestGW_Prueba(i)))^2);
    end
end



%% ==================================================
% 22. SNR
%% ==================================================
SNR_sink = sigSink_real - noiseFloor;
SNR_end  = sigEnd_real  - noiseFloor;
if ~isempty(idxIndoor), SNR_indoor = sigIndoor_real - noiseFloor; end
if ~isempty(idxPrueba),   SNR_Prueba   = sigPrueba_real   - noiseFloor; end
disp("SNR calculado")

%% ==================================================
% 23. PATH LOSS
%% ==================================================
PL_sink = Pt_dBm - sigSink_real;
PL_end  = Pt_dBm - sigEnd_real;
if ~isempty(idxIndoor), PL_indoor = Pt_dBm - sigIndoor_real; end
if ~isempty(idxPrueba),   PL_Prueba   = Pt_dBm - sigPrueba_real;   end
disp("Path Loss calculado")

%% ==================================================
% 24. SF DINÁMICO
%% ==================================================
SF_vals = [7 8 9 10 11 12];
SNR_req = [-7.5 -10 -12.5 -15 -17.5 -20];
sensibilidad_SF = [-123 -126 -129 -132 -134 -137];

function SF_out = asignarSF(sig_real, SNR_vals, SF_vals, SNR_req, sensibilidad_SF)
    SF_out = NaN(length(sig_real), 1);
    for i = 1:length(sig_real)
        for k = 1:length(SF_vals)
            if SNR_vals(i) >= SNR_req(k) && sig_real(i) >= sensibilidad_SF(k)
                SF_out(i) = SF_vals(k);
                break
            end
        end
    end
end

SF_sink = asignarSF(sigSink_real, SNR_sink, SF_vals, SNR_req, sensibilidad_SF);
SF_end  = asignarSF(sigEnd_real,  SNR_end,  SF_vals, SNR_req, sensibilidad_SF);
if ~isempty(idxIndoor), SF_indoor = asignarSF(sigIndoor_real, SNR_indoor, SF_vals, SNR_req, sensibilidad_SF); end
if ~isempty(idxPrueba),   SF_Prueba   = asignarSF(sigPrueba_real,   SNR_Prueba,   SF_vals, SNR_req, sensibilidad_SF); end
disp("SF dinamico calculado")

%% ==================================================
% 25. TABLAS DE RESULTADOS
%% ==================================================
disp("Generando tablas...")

% TABLA SINK — sin margen
TablaSink = table(ID(idxSink), distSink, ID(idxGW(idxBestGW_sink)), ...
    sigSink_real, SNR_sink, SF_sink, PL_sink, ...
    'VariableNames', {'ID','Distancia_m','GW','RSSI_dBm','SNR_dB','SF','PL_dB'});

% TABLA NODOS FINALES — sin margen
TablaEND = table(ID(idxEnd), distEnd, ID(idxGW(idxBestGW_end)), ...
    sigEnd_real, SNR_end, SF_end, PL_end, ...
    'VariableNames', {'ID','Distancia_m','GW','RSSI_dBm','SNR_dB','SF','PL_dB'});

% TABLA INDOOR — sin margen
if ~isempty(idxIndoor)
    TablaINDOOR = table(ID(idxIndoor), distIndoor, ID(idxGW(idxBestGW_indoor)), ...
        sigIndoor_real, SNR_indoor, SF_indoor, PL_indoor, ...
        'VariableNames', {'ID','Distancia_m','GW','RSSI_dBm','SNR_dB','SF','PL_dB'});
end

% TABLA Nodo de Prueba — sin margen
if ~isempty(idxPrueba)
    TablaPrueba = table(ID(idxPrueba), distPrueba, ID(idxGW(idxBestGW_Prueba)), ...
        sigPrueba_real, SNR_Prueba, SF_Prueba, PL_Prueba, ...
        'VariableNames', {'ID','Distancia_m','GW','RSSI_dBm','SNR_dB','SF','PL_dB'});
end

%% ==================================================
% MOSTRAR RESULTADOS EN CONSOLA
%% ==================================================
disp("==================================="); disp("TABLA SINK"); disp("===================================")
disp(TablaSink)
disp("==================================="); disp("TABLA NODOS FINALES");  disp("===================================")
disp(TablaEND)
if ~isempty(idxIndoor)
    disp("==================================="); disp("TABLA INDOOR"); disp("===================================")
    disp(TablaINDOOR)
end
if ~isempty(idxPrueba)
    disp("==================================="); disp("TABLA Nodo de Prueba"); disp("===================================")
    disp(TablaPrueba)
end

disp("==================================="); disp("RESUMEN GENERAL"); disp("===================================")
fprintf("RSSI promedio NODOS FINALES: %.2f dBm\n",     mean(sigEnd_real(sigEnd_real >= sensibilidad_SF(end))));
fprintf("SNR promedio NODOS FINALES: %.2f dB\n",       mean(SNR_end(sigEnd_real >= sensibilidad_SF(end))));
fprintf("Path Loss promedio NODOS FINALES: %.2f dB\n", mean(PL_end(sigEnd_real >= sensibilidad_SF(end))));
fprintf("RSSI promedio SINK: %.2f dBm\n",              mean(sigSink_real(sigSink_real >= sensibilidad_SF(end))));
fprintf("SNR promedio SINK: %.2f dB\n",                mean(SNR_sink(sigSink_real >= sensibilidad_SF(end))));
if ~isempty(idxPrueba)
    fprintf("RSSI promedio Nodo de Prueba: %.2f dBm\n", mean(sigPrueba_real(sigPrueba_real >= sensibilidad_SF(end))));
    fprintf("SNR promedio Nodo de Prueba: %.2f dB\n",   mean(SNR_Prueba(sigPrueba_real >= sensibilidad_SF(end))));
end



%% ==================================================
% 26. RESUMEN DE COBERTURA POR TIPO DE NODO
%% ==================================================
disp("===================================")
disp("RESUMEN DE COBERTURA POR TIPO DE NODO")
disp("===================================")

% Nodos Finales
total_end   = length(idxEnd);
cob_end     = sum(sigEnd_real >= sensibilidad_SF(end));
sin_cob_end = total_end - cob_end;
fprintf("Nodos Finales:     Total=%d | Con cobertura=%d | Sin cobertura=%d (%.1f%%)\n", ...
    total_end, cob_end, sin_cob_end, 100*cob_end/total_end)

% Sink
total_sink   = length(idxSink);
cob_sink     = sum(sigSink_real >= sensibilidad_SF(end));
sin_cob_sink = total_sink - cob_sink;
fprintf("Nodos Sink:        Total=%d | Con cobertura=%d | Sin cobertura=%d (%.1f%%)\n", ...
    total_sink, cob_sink, sin_cob_sink, 100*cob_sink/total_sink)

% Nodos de Prueba
if ~isempty(idxPrueba)
    total_prueba   = length(idxPrueba);
    cob_prueba     = sum(sigPrueba_real >= sensibilidad_SF(end));
    sin_cob_prueba = total_prueba - cob_prueba;
    fprintf("Nodos de Prueba:   Total=%d | Con cobertura=%d | Sin cobertura=%d (%.1f%%)\n", ...
        total_prueba, cob_prueba, sin_cob_prueba, 100*cob_prueba/total_prueba)
end

% --- TOTAL RED PRINCIPAL (sin indoor) ---
total_red = total_end + total_sink;
cob_red   = cob_end  + cob_sink;
if ~isempty(idxPrueba)
    total_red = total_red + total_prueba;
    cob_red   = cob_red   + cob_prueba;
end
fprintf("-----------------------------------\n")
fprintf("TOTAL RED (sin indoor): Total=%d | Con cobertura=%d | Sin cobertura=%d (%.1f%%)\n", ...
    total_red, cob_red, total_red-cob_red, 100*cob_red/total_red)

% --- INDOOR por separado ---
if ~isempty(idxIndoor)
    disp("===================================")
    disp("INDOOR — REFERENCIAL (limitante STL)")
    disp("===================================")
    total_indoor   = length(idxIndoor);
    cob_indoor     = sum(sigIndoor_real >= sensibilidad_SF(end));
    sin_cob_indoor = total_indoor - cob_indoor;
    fprintf("Nodos Indoor:      Total=%d | Con cobertura=%d | Sin cobertura=%d (%.1f%%)\n", ...
        total_indoor, cob_indoor, sin_cob_indoor, 100*cob_indoor/total_indoor)
    disp("NOTA: Indoor sujeto a limitantes del modelo STL")
end

disp("===================================")

%% ==================================================
% 27. MAPA DE COBERTURA RSSI
%% ==================================================
disp("Generando mapa de cobertura RSSI...")

% --- Resolución del grid ---
res_grid = 5; % metros por celda (ajusta según rendimiento)

% --- Límites del campus en coordenadas cartesianas ---
x_min = min(Ve(:,1)); x_max = max(Ve(:,1));
y_min = min(Ve(:,2)); y_max = max(Ve(:,2));

% --- Grid cartesiano ---
xq = x_min:res_grid:x_max;
yq = y_min:res_grid:y_max;
[Xgrid, Ygrid] = meshgrid(xq, yq);

% --- Máscara del footprint del STL (solo celdas dentro del campus) ---
% Proyectamos los vértices STL en 2D y usamos convhull
Ve2D     = Ve(:,1:2);
k_hull   = convhull(Ve2D(:,1), Ve2D(:,2));
in_campus = inpolygon(Xgrid, Ygrid, Ve2D(k_hull,1), Ve2D(k_hull,2));

% --- Recopilar todos los puntos con RSSI conocido ---
% Nodos END + Sink (+ Prueba si existe)
X_pts   = [X(idxEnd);  X(idxSink)];
Y_pts   = [Y(idxEnd);  Y(idxSink)];
sig_pts = [sigEnd_real; sigSink_real];

if ~isempty(idxPrueba)
    X_pts   = [X_pts;   X(idxPrueba)];
    Y_pts   = [Y_pts;   Y(idxPrueba)];
    sig_pts = [sig_pts; sigPrueba_real];
end

% Auxiliares — solo para mapa de cobertura
if ~isempty(idxAux)
    X_pts   = [X_pts;   X(idxAux)];
    Y_pts   = [Y_pts;   Y(idxAux)];
    sig_pts = [sig_pts; sigAux_real];
end

% Filtrar NaN / -Inf
mask_pts = isfinite(sig_pts);
X_pts    = X_pts(mask_pts);
Y_pts    = Y_pts(mask_pts);
sig_pts  = sig_pts(mask_pts);

% --- Interpolación IDW (Inverse Distance Weighting) sobre el grid ---
RSSI_grid = NaN(size(Xgrid));
p_idw     = 2; % exponente IDW

for r = 1:size(Xgrid,1)
    for c = 1:size(Xgrid,2)
        if ~in_campus(r,c), continue; end
        dx   = Xgrid(r,c) - X_pts;
        dy   = Ygrid(r,c) - Y_pts;
        dist = sqrt(dx.^2 + dy.^2);
        if any(dist == 0)
            RSSI_grid(r,c) = sig_pts(dist == 0);
        else
            w = 1 ./ dist.^p_idw;
            RSSI_grid(r,c) = sum(w .* sig_pts) / sum(w);
        end
    end
end

% --- Convertir grid cartesiano → Lat/Lon para el plot ---
Lon_grid = lon_ref + (Xgrid - X_ref) / m_per_deg_lon;
Lat_grid = lat_ref + (Ygrid - Y_ref) / m_per_deg_lat;

% Lat/Lon de GWs y Sink para marcadores
Lon_GW   = lon_ref + (X(idxGW)   - X_ref) / m_per_deg_lon;
Lat_GW   = lat_ref + (Y(idxGW)   - Y_ref) / m_per_deg_lat;
Lon_Sink = lon_ref + (X(idxSink) - X_ref) / m_per_deg_lon;
Lat_Sink = lat_ref + (Y(idxSink) - Y_ref) / m_per_deg_lat;

% --- Figura ---
figure('Position',[100 100 1100 500]);
hold on

% Mapa de calor (solo celdas dentro del campus)
RSSI_plot = RSSI_grid;
RSSI_plot(~in_campus) = NaN;

pcolor(Lon_grid, Lat_grid, RSSI_plot)
shading flat
colormap(jet)
clim([-140 -40])   % rango colorbar igual a la referencia

cb = colorbar;
cb.Label.String = 'RSSI (dBm)';
cb.Label.FontSize = 10;

% Marcadores Gateways
scatter(Lon_GW, Lat_GW, 120, 'k', '^', 'filled', ...
    'DisplayName', 'Gateway')

% Marcadores Sink
scatter(Lon_Sink, Lat_Sink, 120, 'k', 's', 'filled', ...
    'DisplayName', 'Sink')

% Leyenda y etiquetas
legend('Location','southwest','FontSize',9)
xlabel('Longitud',  'FontSize',10)
ylabel('Latitud',   'FontSize',10)
title('Mapa RSSI — ' + nombreEscenario, 'FontSize',12)
grid on
axis tight

% --- Guardar ---
saveas(gcf, carpeta_fig + "/Mapa_Cobertura_RSSI.png")
disp("Mapa de cobertura RSSI guardado")


%% ==================================================
% 28C. SNR PROMEDIO POR SF — LoRa 915 MHz
%% ==================================================
disp("Generando SNR promedio por SF...")

% Reunir SNR de todos los nodos (End + Sink + Prueba)
SNR_todos = [SNR_end; SNR_sink];

if ~isempty(idxPrueba)
    SNR_todos = [SNR_todos; SNR_Prueba];
end

media_snr = zeros(length(SF_vals), 1);
std_snr   = zeros(length(SF_vals), 1);

disp("===================================")
disp("TABLA SNR POR SF")
disp("===================================")

fprintf("%-6s %-15s %-15s\n", ...
    'SF', 'SNR_prom(dB)', 'SNR_min_req(dB)')

for k = 1:length(SF_vals)

    % SNR real de todos los nodos vs umbral mínimo de ese SF
    snr_margen_k = SNR_todos - SNR_req(k);

    validos = isfinite(snr_margen_k);

    media_snr(k) = mean(snr_margen_k(validos));
    std_snr(k)   = std(snr_margen_k(validos));

    fprintf("%-6d %-15.2f %-15.2f\n", ...
        SF_vals(k), ...
        media_snr(k)+SNR_req(k), ...
        SNR_req(k))

end

%% ==================================================
% FIGURA
%% ==================================================
figure('Color','w')
hold on

% Tamaño de figura
set(gcf,'Position',[100 100 1200 700])

% Barras
bar(SF_vals, media_snr, 0.5, ...
    'FaceColor',[0 0.45 0.74], ...
    'DisplayName','SNR promedio sobre umbral por SF')

% Barras de error
errorbar(SF_vals, media_snr, std_snr, ...
    'k.', ...
    'LineWidth',2, ...
    'CapSize',10, ...
    'DisplayName','Desviación estándar')

% Línea umbral mínimo
yline(0, ...
    'r--', ...
    'LineWidth',2, ...
    'DisplayName','Umbral mínimo por SF')

% Línea promedio general
yline(mean(media_snr), ...
    'b--', ...
    'LineWidth',1.5, ...
    'DisplayName',sprintf('Promedio general: %.1f dB', mean(media_snr)))

% Texto sobre barras
for k = 1:length(SF_vals)

    text(SF_vals(k), ...
        media_snr(k) + std_snr(k) + 1.5, ...
        sprintf('%.1f±%.1fdB', media_snr(k), std_snr(k)), ...
        'HorizontalAlignment','center', ...
        'FontSize',8, ...
        'FontWeight','bold')

end

xlabel('Spreading Factor (SF)')
ylabel('SNR sobre umbral mínimo (dB)')

title('Margen SNR por SF — LoRa 915 MHz — ' + nombreEscenario)

% Leyenda fuera del área de datos
legend( ...
    'Location','northoutside', ...
    'Orientation','horizontal')

legend boxoff

xticks(SF_vals)

grid on

% Espacio adicional superior
ylim([0 max(media_snr + std_snr) + 10])

set(gca,'FontSize',11)

% Guardar figura
saveas(gcf, carpeta_fig + "/SNR_Promedio_SF.png")

disp("SNR promedio por SF generado")


%% ==================================================
% 28D. DISTRIBUCIÓN DE SF ASIGNADOS
%% ==================================================
disp("Generando distribución de SF...")

% Nodos Finales + Sink + Nodo de Prueba
SF_todos = [SF_end; SF_sink];
if ~isempty(idxPrueba), SF_todos = [SF_todos; SF_Prueba]; end

conteo_sf   = zeros(length(SF_vals), 1);
total_nodos = length(SF_todos(isfinite(SF_todos)));

for k = 1:length(SF_vals)
    conteo_sf(k) = sum(SF_todos == SF_vals(k));
end

sf_activos   = SF_vals(conteo_sf > 0);
cont_activos = conteo_sf(conteo_sf > 0);

figure; hold on

bar(sf_activos, cont_activos, 0.4, 'FaceColor',[0.47 0.67 0.19], ...
    'DisplayName','Nodos por SF')

% Etiquetas con conteo y porcentaje
for k = 1:length(sf_activos)
    pct = 100 * cont_activos(k) / total_nodos;
    text(sf_activos(k), cont_activos(k) + 0.3, ...
        sprintf('%d (%.0f%%)', cont_activos(k), pct), ...
        'HorizontalAlignment','center', 'FontWeight','bold', 'FontSize',9)
end

% Anotación descriptiva
annotation('textbox', [0.55 0.55 0.38 0.30], ...
    'String', sprintf(['Total nodos: %d\n' ...
    'SF predominante: SF%d\n' ...
    'Nodos en SF7: %d (%.0f%%)\n' ...
    'SF bajo = mayor velocidad\n' ...
    'y menor consumo energético\n' ...
    'Nodos Finales + Sink + Nodo de Prueba'], ...
    total_nodos, sf_activos(1), ...
    conteo_sf(1), 100*conteo_sf(1)/total_nodos), ...
    'FitBoxToText','on', ...
    'BackgroundColor',[0.95 0.95 0.95], ...
    'EdgeColor',[0.7 0.7 0.7], 'FontSize',8)

xlabel('Spreading Factor (SF)')
ylabel('Número de nodos')
title('Distribución de Spreading Factor asignado por nodo — LoRa 915 MHz')
legend('Location','northwest')
xticks(SF_vals)
xlim([6.5 12.5])
grid on

saveas(gcf, carpeta_fig + "/Distribucion_SF.png")
disp("Distribución SF generada")


%% ==================================================
% 30A. RSSI UPLINK VS DISTANCIA
%% ==================================================
disp("Generando RSSI vs Distancia...")
figure; hold on; grid on

% --- Máscaras de cobertura (RSSI >= -137 dBm) ---
mask_end  = isfinite(sigEnd_real)   & sigEnd_real   >= sensibilidad_SF(end);
mask_sink = isfinite(sigSink_real)  & sigSink_real  >= sensibilidad_SF(end);
if ~isempty(idxPrueba)
    mask_prueba = isfinite(sigPrueba_real) & sigPrueba_real >= sensibilidad_SF(end);
end

% --- Umbrales SF7 y SF12 ---
yline(sensibilidad_SF(1), 'r--', 'LineWidth', 1.8, ...
    'DisplayName', sprintf('Sens. SF7 (%d dBm)', sensibilidad_SF(1)))
yline(sensibilidad_SF(end), 'b--', 'LineWidth', 1.8, ...
    'DisplayName', sprintf('Sens. SF12 (%d dBm)', sensibilidad_SF(end)))

% --- Puntos Nodos Finales con cobertura ---
scatter(distEnd(mask_end), sigEnd_real(mask_end), 60, [0.00 0.45 0.74], 'o', 'filled', ...
    'DisplayName','RT — Nodo Final')
idx_end_cob = find(mask_end);
for i = 1:length(idx_end_cob)
    text(distEnd(idx_end_cob(i))+1, sigEnd_real(idx_end_cob(i)), ...
        ID(idxEnd(idx_end_cob(i))), ...
        'Color',[0.00 0.45 0.74], 'FontSize',7)
end

% --- Puntos Sink con cobertura ---
scatter(distSink(mask_sink), sigSink_real(mask_sink), 80, [0.85 0.33 0.10], '^', 'filled', ...
    'DisplayName','RT — Nodo Sink')
idx_sink_cob = find(mask_sink);
for i = 1:length(idx_sink_cob)
    text(distSink(idx_sink_cob(i))+1, sigSink_real(idx_sink_cob(i)), ...
        ID(idxSink(idx_sink_cob(i))), ...
        'Color',[0.85 0.33 0.10], 'FontSize',7)
end

% --- Puntos Nodos de Prueba con cobertura ---
if ~isempty(idxPrueba)
    scatter(distPrueba(mask_prueba), sigPrueba_real(mask_prueba), 80, [0.47 0.67 0.19], 's', 'filled', ...
        'DisplayName','RT — Nodo de Prueba')
    idx_prueba_cob = find(mask_prueba);
    for i = 1:length(idx_prueba_cob)
        text(distPrueba(idx_prueba_cob(i))+1, sigPrueba_real(idx_prueba_cob(i)), ...
            ID(idxPrueba(idx_prueba_cob(i))), ...
            'Color',[0.47 0.67 0.19], 'FontSize',7)
    end
end

xlabel('Distancia al GW más cercano [m]')
ylabel('RSSI Uplink [dBm]')
title('RSSI Uplink vs Distancia — ' + nombreEscenario + ' — 915 MHz')
legend('Location','northeast', 'FontSize', 8)

saveas(gcf, carpeta_fig + "/RSSI_vs_Distancia.png")
disp("RSSI vs Distancia generado")

%% ==================================================
% 30B. PATH LOSS VS DISTANCIA
%% ==================================================
disp("Generando Path Loss vs Distancia...")
figure; hold on

% --- Máscaras de cobertura (RSSI >= -137 dBm = sensibilidad SF12) ---
mask_end  = isfinite(PL_end)   & sigEnd_real   >= sensibilidad_SF(end);
mask_sink = isfinite(PL_sink)  & sigSink_real  >= sensibilidad_SF(end);
if ~isempty(idxPrueba)
    mask_prueba = isfinite(PL_Prueba) & sigPrueba_real >= sensibilidad_SF(end);
end

% --- Curva Friis — solo hasta distancia máxima de nodos con cobertura ---
d_max = max([distEnd(mask_end); distSink(mask_sink)]);
if ~isempty(idxPrueba)
    d_max = max([d_max; distPrueba(mask_prueba)]);
end
d_ref    = linspace(1, d_max*1.1, 200);
PL_friis = 20*log10(d_ref) + 20*log10(freq) + 20*log10(4*pi/3e8);
plot(d_ref, PL_friis, 'k--', 'LineWidth', 1.5, ...
    'DisplayName','Modelo Friis — espacio libre')

% --- Puntos Nodos Finales con cobertura ---
scatter(distEnd(mask_end), PL_end(mask_end), 60, [0 0.45 0.74], 'o', 'filled', ...
    'DisplayName','Nodo Final')
PL_friis_end = 20*log10(distEnd(mask_end)) + 20*log10(freq) + 20*log10(4*pi/3e8);
idx_end_cob  = find(mask_end);
umbral_desviacion = 15;
for i = 1:length(idx_end_cob)
    if (PL_end(idx_end_cob(i)) - PL_friis_end(i)) > umbral_desviacion
        text(distEnd(idx_end_cob(i))+2, PL_end(idx_end_cob(i)), ...
            ID(idxEnd(idx_end_cob(i))), ...
            'Color',[0 0.45 0.74], 'FontSize',7)
    end
end

% --- Puntos Sink con cobertura ---
scatter(distSink(mask_sink), PL_sink(mask_sink), 80, [0.93 0.69 0.13], 'v', 'filled', ...
    'DisplayName','Nodo Sink')
PL_friis_sink = 20*log10(distSink(mask_sink)) + 20*log10(freq) + 20*log10(4*pi/3e8);
idx_sink_cob  = find(mask_sink);
for i = 1:length(idx_sink_cob)
    if (PL_sink(idx_sink_cob(i)) - PL_friis_sink(i)) > umbral_desviacion
        text(distSink(idx_sink_cob(i))+2, PL_sink(idx_sink_cob(i)), ...
            ID(idxSink(idx_sink_cob(i))), ...
            'Color',[0.93 0.69 0.13], 'FontSize',7)
    end
end

% --- Puntos Nodos de Prueba con cobertura ---
if ~isempty(idxPrueba)
    scatter(distPrueba(mask_prueba), PL_Prueba(mask_prueba), 80, [0.47 0.67 0.19], '^', 'filled', ...
        'DisplayName','Nodo de Prueba')
    PL_friis_prueba = 20*log10(distPrueba(mask_prueba)) + 20*log10(freq) + 20*log10(4*pi/3e8);
    idx_prueba_cob  = find(mask_prueba);
    for i = 1:length(idx_prueba_cob)
        if (PL_Prueba(idx_prueba_cob(i)) - PL_friis_prueba(i)) > umbral_desviacion
            text(distPrueba(idx_prueba_cob(i))+2, PL_Prueba(idx_prueba_cob(i)), ...
                ID(idxPrueba(idx_prueba_cob(i))), ...
                'Color',[0.47 0.67 0.19], 'FontSize',7)
        end
    end
end

xlabel('Distancia al Gateway [m]')
ylabel('Path Loss [dB]')
title('Path Loss en función de la distancia al Gateway — ' + nombreEscenario + ' — 915 MHz')
legend('Location','best')
grid on

saveas(gcf, carpeta_fig + "/PathLoss_vs_Distancia.png")
disp("Path Loss vs Distancia generado")

%% ==================================================
% 30C. SNR VS DISTANCIA
%% ==================================================
disp("Generando SNR vs Distancia...")
figure; hold on

% --- Máscaras de cobertura (RSSI >= -137 dBm) ---
mask_end  = isfinite(SNR_end)   & sigEnd_real   >= sensibilidad_SF(end);
mask_sink = isfinite(SNR_sink)  & sigSink_real  >= sensibilidad_SF(end);
if ~isempty(idxPrueba)
    mask_prueba = isfinite(SNR_Prueba) & sigPrueba_real >= sensibilidad_SF(end);
end

% --- Puntos Nodos Finales con cobertura ---
scatter(distEnd(mask_end), SNR_end(mask_end), 60, [0 0.45 0.74], 'o', 'filled', ...
    'DisplayName','Nodo Final')
idx_end_cob = find(mask_end);
umbral_etiqueta = 20;
for i = 1:length(idx_end_cob)
    if SNR_end(idx_end_cob(i)) < umbral_etiqueta
        text(distEnd(idx_end_cob(i))+2, SNR_end(idx_end_cob(i)), ...
            ID(idxEnd(idx_end_cob(i))), ...
            'Color',[0 0.45 0.74], 'FontSize',7)
    end
end

% --- Puntos Sink con cobertura ---
scatter(distSink(mask_sink), SNR_sink(mask_sink), 80, [0.93 0.69 0.13], 'v', 'filled', ...
    'DisplayName','Nodo Sink')
idx_sink_cob = find(mask_sink);
for i = 1:length(idx_sink_cob)
    if SNR_sink(idx_sink_cob(i)) < umbral_etiqueta
        text(distSink(idx_sink_cob(i))+2, SNR_sink(idx_sink_cob(i)), ...
            ID(idxSink(idx_sink_cob(i))), ...
            'Color',[0.93 0.69 0.13], 'FontSize',7)
    end
end

% --- Puntos Nodos de Prueba con cobertura ---
if ~isempty(idxPrueba)
    scatter(distPrueba(mask_prueba), SNR_Prueba(mask_prueba), 80, [0.47 0.67 0.19], '^', 'filled', ...
        'DisplayName','Nodo de Prueba')
    idx_prueba_cob = find(mask_prueba);
    for i = 1:length(idx_prueba_cob)
        if SNR_Prueba(idx_prueba_cob(i)) < umbral_etiqueta
            text(distPrueba(idx_prueba_cob(i))+2, SNR_Prueba(idx_prueba_cob(i)), ...
                ID(idxPrueba(idx_prueba_cob(i))), ...
                'Color',[0.47 0.67 0.19], 'FontSize',7)
        end
    end
end

% --- Umbral mínimo SF12 ---
yline(SNR_req(end), 'r--', 'LineWidth', 2, ...
    'DisplayName', sprintf('Umbral mínimo SF12 (%.1f dB)', SNR_req(end)))

xlabel('Distancia al Gateway [m]')
ylabel('SNR [dB]')
title('SNR en función de la distancia al Gateway — ' + nombreEscenario + ' — 915 MHz')
legend('Location','best')
grid on

saveas(gcf, carpeta_fig + "/SNR_vs_Distancia.png")
disp("SNR vs Distancia generado")

%% ==================================================
% 31. EXPORTAR RESULTADOS
%% ==================================================
disp("Exportando resultados...")

vars_guardar = {'nombreEscenario','TablaSink','TablaEND', ...
    'sigSink_real','sigEnd_real','SNR_sink','SNR_end','SF_sink','SF_end', ...
    'PL_sink','PL_end','distSink','distEnd','noiseFloor','Pt_dBm','freq', ...
    'X','Y','idxGW','idxSink','idxEnd', ...
    'lat_ref','lon_ref','X_ref','Y_ref', ...
    'm_per_deg_lat','m_per_deg_lon','ID','carpeta_fig'};

if ~isempty(idxIndoor)
    vars_guardar = [vars_guardar, {'TablaINDOOR','sigIndoor_real', ...
        'SNR_indoor','SF_indoor','PL_indoor','distIndoor'}];
end

if ~isempty(idxPrueba)
    vars_guardar = [vars_guardar, {'TablaPrueba','sigPrueba_real', ...
        'SNR_Prueba','SF_Prueba','PL_Prueba','distPrueba'}];
end

nombre_mat = carpeta_fig + "/RESULTADOS_" + nombreEscenario + ".mat";
save(nombre_mat, vars_guardar{:})
fprintf("Guardado: %s\n", nombre_mat)
disp("Listo")

