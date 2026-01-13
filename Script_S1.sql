    /* ============================================
       CASO 1
       ============================================ */

DECLARE
-- RUN del cliente a procesar (sin DV)
    v_run_cliente        CLIENTE.NUMRUN%TYPE := 21300628; /* <- cambiar RUN por cada vulta:    
                                                                21242003  KAREN SOFIA PRADENAS MANDIOLA
                                                                22176845  SILVANA MARTINA VALENZUELA DUARTE
                                                                18858542  DENISSE ALICIA DIAZ MIRANDA
                                                                22558061  AMANDA ROMINA LIZANA MARAMBIO
                                                                21300628  LUIS CLAUDIO LUNA JORQUERA*/        

-- Pesos base por cada $100.000
    v_peso_base          NUMBER := 1200;

-- Pesos extra para trabajadores independientes
    v_extra_tramo_1      NUMBER := 100;   -- < 1.000.000
    v_extra_tramo_2      NUMBER := 300;   -- 1.000.001 - 3.000.000
    v_extra_tramo_3      NUMBER := 550;   -- > 3.000.000

-- Tramos
    v_tramo_1_max        NUMBER := 1000000;
    v_tramo_2_max        NUMBER := 3000000;

    /* ================================
       VARIABLES DE PROCESO
       ================================ */

    v_nro_cliente        CLIENTE.NRO_CLIENTE%TYPE;
    v_run_completo       CLIENTE_TODOSUMA.RUN_CLIENTE%TYPE;
    v_nombre_cliente     CLIENTE_TODOSUMA.NOMBRE_CLIENTE%TYPE;
    v_tipo_cliente       TIPO_CLIENTE.NOMBRE_TIPO_CLIENTE%TYPE;

    v_total_monto        NUMBER := 0;
    v_total_pesos        NUMBER := 0;
    v_pesos_base         NUMBER := 0;
    v_pesos_extra        NUMBER := 0;

    v_anio_proceso       NUMBER := EXTRACT(YEAR FROM SYSDATE) - 1;

BEGIN
    /* ============================================
       OBTENER DATOS DEL CLIENTE
       ============================================ */
    SELECT c.nro_cliente,
           c.numrun || '-' || c.dvrun,
           c.pnombre || ' ' || c.snombre || ' ' || c.appaterno || ' ' || c.apmaterno,
           tc.nombre_tipo_cliente
    INTO   v_nro_cliente,
           v_run_completo,
           v_nombre_cliente,
           v_tipo_cliente
    FROM   cliente c
           JOIN tipo_cliente tc ON c.cod_tipo_cliente = tc.cod_tipo_cliente
    WHERE  c.numrun = v_run_cliente;

    /* ============================================
       SUMA DE MONTOS SOLICITADOS DEL AÑO ANTERIOR
       ============================================ */
    SELECT NVL(SUM(monto_solicitado), 0)
    INTO   v_total_monto
    FROM   credito_cliente
    WHERE  nro_cliente = v_nro_cliente
    AND    EXTRACT(YEAR FROM fecha_otorga_cred) = v_anio_proceso;

    /* ============================================
       CÁLCULO DE PESOS BASE
       ============================================ */
    v_pesos_base := TRUNC(v_total_monto / 100000) * v_peso_base;

    /* ============================================
       CÁLCULO DE PESOS EXTRA (SOLO INDEPENDIENTES)
       ============================================ */
    IF v_tipo_cliente = 'Trabajadores independientes' THEN

        IF v_total_monto < v_tramo_1_max THEN
            v_pesos_extra := TRUNC(v_total_monto / 100000) * v_extra_tramo_1;

        ELSIF v_total_monto <= v_tramo_2_max THEN
            v_pesos_extra := TRUNC(v_total_monto / 100000) * v_extra_tramo_2;

        ELSE
            v_pesos_extra := TRUNC(v_total_monto / 100000) * v_extra_tramo_3;
        END IF;

    END IF;

    /* ============================================
       TOTAL DE PESOS TODOSUMA
       ============================================ */
    v_total_pesos := v_pesos_base + v_pesos_extra;

    /* ============================================
       INSERTAR RESULTADO EN CLIENTE_TODOSUMA
       ============================================ */
    INSERT INTO cliente_todosuma
    (nro_cliente,
     run_cliente,
     nombre_cliente,
     tipo_cliente,
     monto_solic_creditos,
     monto_pesos_todosuma)
    VALUES
    (v_nro_cliente,
     v_run_completo,
     v_nombre_cliente,
     v_tipo_cliente,
     v_total_monto,
     v_total_pesos);

    COMMIT;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Cliente no existe o no tiene créditos en el período.');

    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
        ROLLBACK;
END;
/

--Tabla informe:
SELECT
    nro_cliente              AS "NRO_CLIENTE",
    run_cliente              AS "RUN_CLIENTE",
    nombre_cliente           AS "NOMBRE_CLIENTE",
    tipo_cliente             AS "TIPO_CLIENTE",
    monto_solic_creditos     AS "MONTO_SOLIC_CREDITOS",
    monto_pesos_todosuma     AS "MONTO_PESOS_TODOSUMA"
FROM cliente_todosuma
ORDER BY MONTO_SOLIC_CREDITOS DESC;



    /* ============================================
       CASO 2
       ============================================ */
       
DECLARE
    /* =====================================================
       PARÁMETROS DE ENTRADA
       ===================================================== */
    v_nro_cliente        CREDITO_CLIENTE.NRO_CLIENTE%TYPE := 5; 
    /* para obtener el nro de cliente segun el crédito:
    SELECT DISTINCT
        nro_cliente, nro_solic_credito
    FROM   credito_cliente
    WHERE  nro_solic_credito IN (2001, 3004, 2004)
    ORDER BY nro_cliente;
                                                                    */
    v_nro_solic_credito  CREDITO_CLIENTE.NRO_SOLIC_CREDITO%TYPE := 2001; 
    v_cant_cuotas_post   NUMBER := 2;

    /* =====================================================
       VARIABLES DE PROCESO
       ===================================================== */
    v_cod_credito        CREDITO_CLIENTE.COD_CREDITO%TYPE;
    v_tipo_credito       VARCHAR2(20);

    v_nro_ultima_cuota   CUOTA_CREDITO_CLIENTE.NRO_CUOTA%TYPE;
    v_fecha_ultima_cuota CUOTA_CREDITO_CLIENTE.FECHA_VENC_CUOTA%TYPE;
    v_valor_ultima_cuota CUOTA_CREDITO_CLIENTE.VALOR_CUOTA%TYPE;

    v_interes            NUMBER := 0;
    v_nueva_fecha        DATE;
    v_nuevo_valor        NUMBER;

    v_total_creditos     NUMBER := 0;
    v_anio_proceso       NUMBER := EXTRACT(YEAR FROM SYSDATE) - 1;

BEGIN
    /* =====================================================
       OBTENER CÓDIGO DE CRÉDITO
       ===================================================== */
    SELECT cod_credito
    INTO   v_cod_credito
    FROM   credito_cliente
    WHERE  nro_solic_credito = v_nro_solic_credito
    AND    nro_cliente       = v_nro_cliente;

    /* =====================================================
       DETERMINAR TIPO DE CRÉDITO (PL/SQL)
       ===================================================== */
    IF v_cod_credito = 1 THEN
        v_tipo_credito := 'HIPOTECARIO';
    ELSIF v_cod_credito = 2 THEN
        v_tipo_credito := 'CONSUMO';
    ELSIF v_cod_credito = 3 THEN
        v_tipo_credito := 'AUTOMOTRIZ';
    END IF;

    /* =====================================================
       OBTENER ÚLTIMA CUOTA DEL CRÉDITO
       ===================================================== */
    SELECT nro_cuota,
           fecha_venc_cuota,
           valor_cuota
    INTO   v_nro_ultima_cuota,
           v_fecha_ultima_cuota,
           v_valor_ultima_cuota
    FROM   cuota_credito_cliente
    WHERE  nro_solic_credito = v_nro_solic_credito
    AND    nro_cuota = (
            SELECT MAX(nro_cuota)
            FROM   cuota_credito_cliente
            WHERE  nro_solic_credito = v_nro_solic_credito
           );

    /* =====================================================
       DEFINICIÓN DE TASA SEGÚN TIPO DE CRÉDITO
       ===================================================== */
    IF v_tipo_credito = 'HIPOTECARIO' THEN
        IF v_cant_cuotas_post = 1 THEN
            v_interes := 0;
        ELSE
            v_interes := 0.005;
        END IF;

    ELSIF v_tipo_credito = 'CONSUMO' THEN
        v_interes := 0.01;

    ELSIF v_tipo_credito = 'AUTOMOTRIZ' THEN
        v_interes := 0.02;
    END IF;

    /* =====================================================
       GENERACIÓN DE NUEVAS CUOTAS
       ===================================================== */
    FOR i IN 1 .. v_cant_cuotas_post LOOP

        v_nueva_fecha := ADD_MONTHS(v_fecha_ultima_cuota, i);
        v_nuevo_valor := v_valor_ultima_cuota +
                         (v_valor_ultima_cuota * v_interes);

        INSERT INTO cuota_credito_cliente
        (nro_solic_credito,
         nro_cuota,
         fecha_venc_cuota,
         valor_cuota,
         fecha_pago_cuota,
         monto_pagado,
         saldo_por_pagar,
         cod_forma_pago)
        VALUES
        (v_nro_solic_credito,
         v_nro_ultima_cuota + i,
         v_nueva_fecha,
         ROUND(v_nuevo_valor),
         NULL,
         NULL,
         NULL,
         NULL);
    END LOOP;

    /* =====================================================
       VERIFICAR SI EL CLIENTE TUVO MÁS DE UN CRÉDITO
       EL AÑO ANTERIOR
       ===================================================== */
    SELECT COUNT(*)
    INTO   v_total_creditos
    FROM   credito_cliente
    WHERE  nro_cliente = v_nro_cliente
    AND    EXTRACT(YEAR FROM fecha_otorga_cred) = v_anio_proceso;

    /* =====================================================
       CONDONACIÓN DE ÚLTIMA CUOTA ORIGINAL
       ===================================================== */
    IF v_total_creditos > 1 THEN
        UPDATE cuota_credito_cliente
        SET    fecha_pago_cuota = fecha_venc_cuota,
               monto_pagado     = valor_cuota
        WHERE  nro_solic_credito = v_nro_solic_credito
        AND    nro_cuota         = v_nro_ultima_cuota;
    END IF;

    COMMIT;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Cliente o crédito no encontrado.');
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(SQLERRM);
        ROLLBACK;
END;

-- Tabla informe:
SELECT
    nro_solic_credito    AS "NRO_SOLIC_CREDITO",
    nro_cuota            AS "NRO_CUOTA",
    fecha_venc_cuota     AS "FECHA_VENC_CUOTA",
    valor_cuota          AS "VALOR_CUOTA",
    fecha_pago_cuota     AS "FECHA_PAGO_CUOTA",
    monto_pagado         AS "MONTO_PAGADO",
    saldo_por_pagar      AS "SALDO_POR_PAGAR",
    cod_forma_pago       AS "COD_FORMA_PAGO"
FROM cuota_credito_cliente
WHERE nro_solic_credito IN (2001)
ORDER BY nro_solic_credito, nro_cuota;

