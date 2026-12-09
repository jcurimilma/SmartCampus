%% ==================================================
% SCRIPT_MEJOR_ESCENARIO.m
% Selección del mejor escenario LoRaWAN
% Criterios: Cobertura 50% + RSSI 30% + SNR 20%
%% ==================================================
clear; clear all; close all;

%% ==================================================
% 1. DEFINIR ESCENARIOS Y RUTAS
%% ==================================================
escenarios = {
    "ESCENARIO GW1 Y GW3", "FIGURAS_ESCENARIO 1 - GW1 Y GW3/RESULTADOS_ESCENARIO 1 - GW1 Y GW3.mat";
    "ESCENARIO GW1 Y GW4", "FIGURAS_ESCENARIO 2 - GW1 Y GW4/RESULTADOS_ESCENARIO 2 - GW1 Y GW4.mat";
    "ESCENARIO GW2 Y GW3", "FIGURAS_ESCENARIO 3 - GW2 Y GW3/RESULTADOS_ESCENARIO 3 - GW2 Y GW3.mat";
    "ESCENARIO GW2 Y GW4", "FIGURAS_ESCENARIO 4 - GW2 Y GW4/RESULTADOS_ESCENARIO 4 - GW2 Y GW4.mat"
};

n_esc = size(escenarios, 1);

%% ==================================================
% 2. PESOS
%% ==================================================
w_cob  = 0.50;
w_rssi = 0.30;
w_snr  = 0.20;
sensibilidad_SF_min = -137;

%% ==================================================
% 3. EXTRAER MÉTRICAS
%% ==================================================
nombres     = strings(n_esc, 1);
cob_pct     = zeros(n_esc, 1);
rssi_prom   = zeros(n_esc, 1);
snr_prom    = zeros(n_esc, 1);
total_nodos = zeros(n_esc, 1);
nodos_cob   = zeros(n_esc, 1);
nodos_sin   = zeros(n_esc, 1);

for e = 1:n_esc
    nombre = escenarios{e,1};
    ruta   = escenarios{e,2};
    fprintf("Cargando: %s\n", nombre)
    datos = load(ruta);
    nombres(e) = nombre;

    sig_todos = [datos.sigEnd_real; datos.sigSink_real];
    snr_todos = [datos.SNR_end;     datos.SNR_sink];
    if isfield(datos, 'sigPrueba_real')
        sig_todos = [sig_todos; datos.sigPrueba_real];
        snr_todos = [snr_todos; datos.SNR_Prueba];
    end

    mask_cob       = sig_todos >= sensibilidad_SF_min;
    total_nodos(e) = length(sig_todos);
    nodos_cob(e)   = sum(mask_cob);
    nodos_sin(e)   = total_nodos(e) - nodos_cob(e);
    cob_pct(e)     = 100 * nodos_cob(e) / total_nodos(e);
    rssi_prom(e)   = mean(sig_todos(mask_cob));
    snr_prom(e)    = mean(snr_todos(mask_cob));
end

%% ==================================================
% 4. NORMALIZACIÓN Y SCORE
%% ==================================================
cob_norm  = (cob_pct  - min(cob_pct))  / (max(cob_pct)  - min(cob_pct)  + eps);
rssi_norm = (rssi_prom - min(rssi_prom)) / (max(rssi_prom) - min(rssi_prom) + eps);
snr_norm  = (snr_prom  - min(snr_prom))  / (max(snr_prom)  - min(snr_prom)  + eps);
score = w_cob * cob_norm + w_rssi * rssi_norm + w_snr * snr_norm;
[score_ord, idx_ord] = sort(score, 'descend');

nombres_cortos = ["GW1+GW3", "GW1+GW4", "GW2+GW3", "GW2+GW4"];
[~, mejor] = max(score);

%% ==================================================
% 5. CONSOLA
%% ==================================================
disp("=== SCRIPT FINALIZADO ===")
fprintf("MEJOR ESCENARIO: %s\n", nombres(idx_ord(1)))
fprintf("Score: %.4f | Cobertura: %.1f%% | RSSI: %.2f dBm | SNR: %.2f dB\n", ...
    score_ord(1), cob_pct(idx_ord(1)), rssi_prom(idx_ord(1)), snr_prom(idx_ord(1)))

%% ==================================================
% 6. TABLA COMPARATIVA — figura normal
%% ==================================================

% Construir data_tabla
col_names = {'Escenario','Cobertura(%)','RSSI(dBm)','SNR(dB)', ...
             'Nodos Cob.','Nodos Sin Cob.','Score','Ranking'};

data_tabla = {};
for i = 1:n_esc
    e = idx_ord(i);
    if i == 1
        ranking = sprintf('#%d <- MEJOR', i);
    else
        ranking = sprintf('#%d', i);
    end
    data_tabla{i,1} = char(nombres(e));
    data_tabla{i,2} = sprintf('%.1f%%', cob_pct(e));
    data_tabla{i,3} = sprintf('%.2f', rssi_prom(e));
    data_tabla{i,4} = sprintf('%.2f', snr_prom(e));
    data_tabla{i,5} = sprintf('%d', nodos_cob(e));
    data_tabla{i,6} = sprintf('%d', nodos_sin(e));
    data_tabla{i,7} = sprintf('%.4f', score_ord(i));
    data_tabla{i,8} = ranking;
end

% Figura tabla
fig_tabla = figure('Position',[50 50 1300 500], 'Color','w');

annotation('textbox',[0.05 0.88 0.90 0.08], ...
    'String','Comparativa de Escenarios LoRaWAN — Selección del Mejor Escenario', ...
    'FontSize',14, 'FontWeight','bold', ...
    'HorizontalAlignment','center', 'EdgeColor','none')

annotation('textbox',[0.05 0.80 0.90 0.06], ...
    'String', sprintf('Pesos: Cobertura %.0f%% | RSSI %.0f%% | SNR %.0f%%', ...
    w_cob*100, w_rssi*100, w_snr*100), ...
    'FontSize',11, 'HorizontalAlignment','center', 'EdgeColor','none')

uit = uitable(fig_tabla, ...
    'Data', data_tabla, ...
    'ColumnName', col_names, ...
    'Position', [30 80 1240 310], ...
    'ColumnWidth', {180,100,90,90,90,110,80,120}, ...
    'FontSize',12);

% Resaltar mejor escenario en verde
style = uistyle('BackgroundColor',[0.70 0.93 0.70]);
addStyle(uit, style, 'row', 1);

annotation('textbox',[0.05 0.02 0.90 0.06], ...
    'String', sprintf('MEJOR ESCENARIO: %s  |  Score: %.4f  |  Cobertura: %.1f%%  |  RSSI: %.2f dBm  |  SNR: %.2f dB', ...
    nombres(idx_ord(1)), score_ord(1), cob_pct(idx_ord(1)), rssi_prom(idx_ord(1)), snr_prom(idx_ord(1))), ...
    'FontSize',11, 'FontWeight','bold', ...
    'Color',[0.00 0.45 0.74], ...
    'HorizontalAlignment','center', 'EdgeColor','none')

%% ==================================================
% 7. COMPARATIVA DE MÉTRICAS — figura normal
%% ==================================================
fig_metricas = figure('Position',[100 100 1200 500], 'Color','w');

subplot(1,3,1)
bar(1:n_esc, cob_pct, 0.5, 'FaceColor',[0.47 0.67 0.19])
hold on
for i = 1:n_esc
    text(i, cob_pct(i)+0.3, sprintf('%.1f%%', cob_pct(i)), ...
        'HorizontalAlignment','center', 'FontSize',10, 'FontWeight','bold')
end
xticks(1:n_esc); xticklabels(nombres_cortos); xtickangle(15)
ylabel('Cobertura (%)'); title('Cobertura por Escenario'); grid on
ylim([min(cob_pct)-2 103])

subplot(1,3,2)
bar(1:n_esc, rssi_prom, 0.5, 'FaceColor',[0.00 0.45 0.74])
hold on
for i = 1:n_esc
    text(i, rssi_prom(i)+0.3, sprintf('%.1f dBm', rssi_prom(i)), ...
        'HorizontalAlignment','center', 'FontSize',10, 'FontWeight','bold')
end
xticks(1:n_esc); xticklabels(nombres_cortos); xtickangle(15)
ylabel('RSSI promedio (dBm)'); title('RSSI promedio por Escenario'); grid on

subplot(1,3,3)
bar(1:n_esc, snr_prom, 0.5, 'FaceColor',[0.85 0.33 0.10])
hold on
for i = 1:n_esc
    text(i, snr_prom(i)+0.3, sprintf('%.1f dB', snr_prom(i)), ...
        'HorizontalAlignment','center', 'FontSize',10, 'FontWeight','bold')
end
xticks(1:n_esc); xticklabels(nombres_cortos); xtickangle(15)
ylabel('SNR promedio (dB)'); title('SNR promedio por Escenario'); grid on

sgtitle('Comparativa de métricas por escenario — LoRaWAN 915 MHz')

%% ==================================================
% 8. SCORE FINAL — figura normal
%% ==================================================
fig_score = figure('Position',[100 100 800 500], 'Color','w');
hold on

colores_bar = repmat([0.75 0.75 0.75], n_esc, 1);
colores_bar(mejor,:) = [0.00 0.45 0.74];

for e = 1:n_esc
    bar(e, score(e), 0.5, 'FaceColor', colores_bar(e,:))
end

for e = 1:n_esc
    text(e, score(e)+0.015, sprintf('%.4f', score(e)), ...
        'HorizontalAlignment','center', 'FontSize',10, 'FontWeight','bold')
end

text(mejor, score(mejor)+0.045, '★ MEJOR', ...
    'HorizontalAlignment','center', 'FontSize',12, ...
    'Color',[0.00 0.45 0.74], 'FontWeight','bold')

xticks(1:n_esc); xticklabels(nombres_cortos); xtickangle(15)
ylabel('Score ponderado (0 a 1)')
title(sprintf('Score Final por Escenario — Cobertura %.0f%% + RSSI %.0f%% + SNR %.0f%%', ...
    w_cob*100, w_rssi*100, w_snr*100))
grid on; ylim([0 1.2])

%% ==================================================
% 9. GUARDAR FIGURAS
%% ==================================================
carpeta_mejor = "FIGURAS_MEJOR_ESCENARIO";
if ~exist(carpeta_mejor, 'dir'), mkdir(carpeta_mejor); end

exportapp(fig_tabla,     carpeta_mejor + "/Tabla_Comparativa.png")
saveas(fig_metricas,  carpeta_mejor + "/Comparativa_Metricas.png")
saveas(fig_score,     carpeta_mejor + "/Score_Final.png")

fprintf("Figuras guardadas en: %s\n", carpeta_mejor)