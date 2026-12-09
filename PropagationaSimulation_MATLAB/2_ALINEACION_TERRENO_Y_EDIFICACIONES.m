clear; clc; close all;

%% ==================================================
% CARGAR STL
%% ==================================================

TR_terreno   = stlread("TERRENO_INTERPOLADO.stl");
TR_edificios = stlread("EDIFICACIONES_CAMPUS_3D.stl");

Vt = TR_terreno.Points;
Ft = TR_terreno.ConnectivityList;

Ve = TR_edificios.Points;
Fe = TR_edificios.ConnectivityList;

fprintf("Alineando con ICP...\n");

%% ==================================================
% MUESTREO
%% ==================================================

Vt_sample = datasample(Vt, min(50000,size(Vt,1)), 'Replace',false);
Ve_sample = datasample(Ve, min(20000,size(Ve,1)), 'Replace',false);

%% ==================================================
% CORRESPONDENCIAS XY
%% ==================================================

idx = knnsearch(Ve_sample(:,1:2), Vt_sample(:,1:2));

%% ==================================================
% ICP RÍGIDO
%% ==================================================

H = zeros(3);

for i = 1:size(Vt_sample,1)
    p = Ve_sample(idx(i),:)';
    q = Vt_sample(i,:)';
    H = H + p*q';
end

[U,~,Vs] = svd(H);
R = Vs*U';

if det(R) < 0
    Vs(:,3) = -Vs(:,3);
    R = Vs*U';
end

%% ==================================================
% BLOQUEAR ROTACIÓN Z
%% ==================================================

R(3,:) = [0 0 1];
R(:,3) = [0;0;1];

%% ==================================================
% TRASLACIÓN
%% ==================================================

t = mean(Ve_sample,1)' - R*mean(Vt_sample,1)';

%% ==================================================
% BLOQUEAR TRASLACIÓN Z
%% ==================================================

t(3) = 0;

%% ==================================================
% TRANSFORMAR TERRENO
%% ==================================================

Vt_transformado = (R * Vt' + t)';

%% ==================================================
% CONSERVAR Z ORIGINAL
%% ==================================================

Vt_transformado(:,3) = Vt(:,3);

fprintf("ICP completado\n");
fprintf("Traslacion XY:\n");
fprintf("Tx = %.2f m\n", t(1));
fprintf("Ty = %.2f m\n", t(2));
fprintf("Z original conservada\n");

%% ==================================================
% VISUALIZACIÓN ICP
%% ==================================================

figure('Position',[100,100,1400,600],'Color','w');

subplot(1,2,1); hold on;
plot3(Vt(:,1), Vt(:,2), Vt(:,3), 'g.', 'MarkerSize',2);
plot3(Ve(:,1), Ve(:,2), Ve(:,3), 'r.', 'MarkerSize',4);
axis equal; view(45,30); grid on;
title('Antes ICP');
legend('Terreno','Edificios');

subplot(1,2,2); hold on;
plot3(Vt_transformado(:,1), Vt_transformado(:,2), Vt_transformado(:,3), 'g.', 'MarkerSize',2);
plot3(Ve(:,1), Ve(:,2), Ve(:,3), 'r.', 'MarkerSize',4);
axis equal; view(45,30); grid on;
title('Despues ICP');
legend('Terreno','Edificios');

sgtitle('ICP CORREGIDO');

%% ==================================================
% RECONSTRUIR SUPERFICIE TERRENO
%% ==================================================

[Xq,Yq] = meshgrid(...
    linspace(min(Vt_transformado(:,1)), max(Vt_transformado(:,1)), 200), ...
    linspace(min(Vt_transformado(:,2)), max(Vt_transformado(:,2)), 200));

Zq = griddata(...
    Vt_transformado(:,1), ...
    Vt_transformado(:,2), ...
    Vt_transformado(:,3), ...
    Xq, Yq, 'linear');

%% ==================================================
% RELLENO NaN
%% ==================================================

Zq(isnan(Zq)) = mean(Vt_transformado(:,3), 'omitnan');

%% ==================================================
% RECORTE BORDES
%% ==================================================

margen = 10;
Xq = Xq(margen:end-margen, margen:end-margen);
Yq = Yq(margen:end-margen, margen:end-margen);
Zq = Zq(margen:end-margen, margen:end-margen);

%% ==================================================
% GENERAR MALLA TERRENO
%% ==================================================

[nrows, ncols] = size(Zq);
X_flat = Xq(:);
Y_flat = Yq(:);
Z_flat = Zq(:);

Vt_new = [X_flat, Y_flat, Z_flat];

Ft_new = [];
for r = 1:nrows-1
    for c = 1:ncols-1
        v1 = (r-1)*ncols + c;
        v2 = (r-1)*ncols + c + 1;
        v3 = r*ncols + c;
        v4 = r*ncols + c + 1;
        Ft_new = [Ft_new; v1 v2 v4];
        Ft_new = [Ft_new; v1 v4 v3];
    end
end

%% ==================================================
% INTERPOLADOR DEL TERRENO
%% ==================================================

F_interp = scatteredInterpolant(...
    Vt_transformado(:,1), ...
    Vt_transformado(:,2), ...
    Vt_transformado(:,3), ...
    'natural', 'nearest');

%% ==================================================
% Z MÍNIMA DEL EDIFICIO
%% ==================================================

z_min_edificio = min(Ve(:,3));

fprintf("Z min edificio: %.2f\n", z_min_edificio);

%% ==================================================
% AJUSTE VERTICAL EDIFICIOS AL TERRENO
%% ==================================================

z_base_edificios = F_interp(Ve(:,1), Ve(:,2));

Ve_ajustado = Ve;
Ve_ajustado(:,3) = Ve(:,3) - z_min_edificio + z_base_edificios;

%% ==================================================
% GUARDAR TRANSFORMACIÓN PARA SCRIPT 3
%% ==================================================

save("icp_transform.mat", ...
    "R", "t", "F_interp", "z_min_edificio");

fprintf("Transformacion guardada en icp_transform.mat\n");

%% ==================================================
% COMBINAR TERRENO + EDIFICIOS
%% ==================================================

V_total = [Vt_new; Ve_ajustado];
F_total = [Ft_new; Fe + size(Vt_new,1)];

TR_final = triangulation(F_total, V_total);

%% ==================================================
% VERIFICAR ANTES DE EXPORTAR
%% ==================================================

stlwrite(TR_final, "CAMPUS_ICP_PERFECTO.stl");
fprintf("STL final generado\n");

checker_final = stlFileChecker("CAMPUS_ICP_PERFECTO.stl")

%% ==================================================
% EXPORTAR
%% ==================================================

stlwrite(TR_final, "CAMPUS_ICP_PERFECTO.stl");

fprintf("STL final generado\n");

%% ==================================================
% VISOR
%% ==================================================

siteviewer("SceneModel", "CAMPUS_ICP_PERFECTO.stl");

fprintf("SiteViewer listo\n");