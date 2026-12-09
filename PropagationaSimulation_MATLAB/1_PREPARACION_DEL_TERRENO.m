clear
clc
close all

fprintf("Leyendo DEM...\n")

[Z_dem, R] = readgeoraster("CAMPUS_TERRENO.dt2");

Z_dem = double(Z_dem);
Z_dem(Z_dem < -100) = NaN;
Z_dem(Z_dem > 9000) = NaN;
Z_dem = fillmissing(Z_dem, 'nearest');

[rows, cols] = size(Z_dem);
fprintf("DEM original: %d x %d\n", rows, cols)

[xIntrinsic, yIntrinsic] = meshgrid(1:cols, 1:rows);

[Lat, Lon] = intrinsicToGeographic(R, xIntrinsic, yIntrinsic);

% Recorte campus
lat_min = -4.0420; lat_max = -4.0300;
lon_min = -79.2140; lon_max = -79.1980;

mask = Lat >= lat_min & Lat <= lat_max & ...
       Lon >= lon_min & Lon <= lon_max;

rows_valid = find(any(mask,2));
cols_valid = find(any(mask,1));

Z_crop   = Z_dem(rows_valid, cols_valid);
Lat_crop = Lat(rows_valid, cols_valid);
Lon_crop = Lon(rows_valid, cols_valid);

% Interpolación
factor_interp = 4;
[Xq,Yq] = meshgrid(...
    linspace(1, size(Z_crop,2), size(Z_crop,2)*factor_interp), ...
    linspace(1, size(Z_crop,1), size(Z_crop,1)*factor_interp));

Z_crop   = interp2(Z_crop,   Xq, Yq, 'cubic');
Lat_crop = interp2(Lat_crop, Xq, Yq, 'linear');
Lon_crop = interp2(Lon_crop, Xq, Yq, 'linear');

% Suavizar
Z_crop = imgaussfilt(Z_crop, 2);

% Convertir a UTM
utm = projcrs(32717);
[X, Y] = projfwd(utm, Lat_crop, Lon_crop);

%% ==================================================
% CORRECCIÓN DE ALTURA CON PUNTO DE REFERENCIA
%% ==================================================

% Punto de referencia conocido
X_ref  = 699525.053;
Y_ref  = 9553949.285;
Z_real = 2141;

% Encontrar punto más cercano en el grid
dist = sqrt((X - X_ref).^2 + (Y - Y_ref).^2);
[~, idx] = min(dist(:));
Z_dem_ref = Z_crop(idx);

fprintf("Z DEM en punto referencia: %.2f\n", Z_dem_ref)
fprintf("Z real punto referencia:   %.2f\n", Z_real)

% Corregir toda la superficie sumando la diferencia
offset_z = Z_real - Z_dem_ref;
Z_crop = Z_crop + offset_z;

fprintf("Offset aplicado: %.2f m\n", offset_z)

%% ==================================================
% NORMALIZAR Z RELATIVA A LA BASE DEL CAMPUS
%% ==================================================

Z_crop = Z_crop - min(Z_crop(:));

%% ==================================================
% GENERAR STL
%% ==================================================

fprintf("Generando STL...\n")

% Generar vértices como matriz plana
[nrows, ncols] = size(Z_crop);
X_flat = X(:);
Y_flat = Y(:);
Z_flat = Z_crop(:);

V = [X_flat, Y_flat, Z_flat];

% Generar caras con índices correctos compartiendo vértices
F = [];
for r = 1:nrows-1
    for c = 1:ncols-1
        % Índices de los 4 vértices del quad
        v1 = (r-1)*ncols + c;
        v2 = (r-1)*ncols + c + 1;
        v3 = r*ncols + c;
        v4 = r*ncols + c + 1;

        % Dividir quad en 2 triángulos consistentes
        F = [F; v1 v2 v4];
        F = [F; v1 v4 v3];
    end
end

% Crear triangulación limpia
TR = triangulation(F, V);

% Guardar primero
stlwrite(TR, "TERRENO_INTERPOLADO.stl");
fprintf("STL generado correctamente\n")


% Verificar después
checker_terreno = stlFileChecker("TERRENO_INTERPOLADO.stl")
%% ==================================================
% VISUALIZACIÓN
%% ==================================================

figure
trisurf(TR, ...
    'FaceColor', [0.6 0.8 0.6], ...
    'EdgeColor', 'none')
axis equal
view(3)
camlight
lighting gouraud
title("Terreno corregido con punto de referencia")