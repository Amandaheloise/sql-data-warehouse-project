/*
===============================================================================
Stored Procedure: Load Silver Layer (Bronze -> Silver)
===============================================================================
Script Purpose:
    This stored procedure performs the ETL (Extract, Transform, Load) process to
    populate the 'silver' schema tables from the 'bronze' schema in Snowflake.
    Actions Performed:
    - Truncates Silver tables.
    - Inserts transformed and cleansed data from Bronze into Silver tables.

Parameters:
    None.
      This stored procedure does not accept any parameters or return any values.

Usage Example:
    CALL silver.load_silver();
===============================================================================
*/

CREATE OR REPLACE PROCEDURE silver.load_silver()
RETURNS VARCHAR
LANGUAGE SQL
AS
$$
DECLARE
    start_time TIMESTAMP_NTZ;
    end_time TIMESTAMP_NTZ;
    batch_start_time TIMESTAMP_NTZ;
    batch_end_time TIMESTAMP_NTZ;
    log_msg VARCHAR DEFAULT '';
BEGIN
    batch_start_time := CURRENT_TIMESTAMP();
    log_msg := log_msg || '================================================' || CHR(10);
    log_msg := log_msg || 'Loading Silver Layer' || CHR(10);
    log_msg := log_msg || '================================================' || CHR(10);
    log_msg := log_msg || '------------------------------------------------' || CHR(10);
    log_msg := log_msg || 'Loading CRM Tables' || CHR(10);
    log_msg := log_msg || '------------------------------------------------' || CHR(10);

    -- Loading silver.crm_cust_info
    start_time := CURRENT_TIMESTAMP();
    TRUNCATE TABLE silver.crm_cust_info;
    INSERT INTO silver.crm_cust_info (
        cst_id,
        cst_key,
        cst_firstname,
        cst_lastname,
        cst_marital_status,
        cst_gndr,
        cst_create_date
    )
    SELECT
        cst_id,
        cst_key,
        TRIM(cst_firstname) AS cst_firstname,
        TRIM(cst_lastname)  AS cst_lastname,
        CASE
            WHEN UPPER(TRIM(cst_marital_status)) = 'S' THEN 'Single'
            WHEN UPPER(TRIM(cst_marital_status)) = 'M' THEN 'Married'
            ELSE 'n/a'
        END                 AS cst_marital_status, -- Normalize marital status values to readable format
        CASE
            WHEN UPPER(TRIM(cst_gndr)) = 'F' THEN 'Female'
            WHEN UPPER(TRIM(cst_gndr)) = 'M' THEN 'Male'
            ELSE 'n/a'
        END                 AS cst_gndr,           -- Normalize gender values to readable format
        cst_create_date
    FROM (
        SELECT
            *,
            ROW_NUMBER() OVER (PARTITION BY cst_id ORDER BY cst_create_date DESC) AS flag_last
        FROM bronze.crm_cust_info
        WHERE cst_id IS NOT NULL
    ) t
    WHERE flag_last = 1; -- Select the most recent record per customer
    end_time := CURRENT_TIMESTAMP();
    log_msg := log_msg || '>> silver.crm_cust_info Load Duration: ' || TIMESTAMPDIFF(SECOND, start_time, end_time) || ' seconds' || CHR(10);

    -- Loading silver.crm_prd_info
    start_time := CURRENT_TIMESTAMP();
    TRUNCATE TABLE silver.crm_prd_info;
    INSERT INTO silver.crm_prd_info (
        prd_id,
        cat_id
        prd_key,
        prd_nm,
        prd_cost,
        prd_line,
        prd_start_dt,
        prd_end_dt
    )
    SELECT
        prd_id,
        REPLACE(SUBSTR(prd_key, 1, 5), '-', '_') AS cat_id,  -- Extract category ID
        SUBSTR(prd_key, 7)                        AS prd_key, -- Extract product key
        prd_nm,
        ZEROIFNULL(prd_cost)                      AS prd_cost,
        CASE
            WHEN UPPER(TRIM(prd_line)) = 'M' THEN 'Mountain'
            WHEN UPPER(TRIM(prd_line)) = 'R' THEN 'Road'
            WHEN UPPER(TRIM(prd_line)) = 'S' THEN 'Other Sales'
            WHEN UPPER(TRIM(prd_line)) = 'T' THEN 'Touring'
            ELSE 'n/a'
        END                                       AS prd_line, -- Map product line codes to descriptive values
        CAST(prd_start_dt AS DATE)                AS prd_start_dt,
        DATEADD(
            DAY,
            -1,
            LEAD(CAST(prd_start_dt AS DATE)) OVER (PARTITION BY prd_key ORDER BY CAST(prd_start_dt AS DATE))
        ) AS prd_end_dt -- Calculate end date as one day before the next start date
    FROM bronze.crm_prd_info;
    end_time := CURRENT_TIMESTAMP();
    log_msg := log_msg || '>> silver.crm_prd_info Load Duration: ' || TIMESTAMPDIFF(SECOND, start_time, end_time) || ' seconds' || CHR(10);

    -- Loading silver.crm_sales_details
    start_time := CURRENT_TIMESTAMP();
    TRUNCATE TABLE silver.crm_sales_details;
    INSERT INTO silver.crm_sales_details (
        sls_ord_num,
        sls_prd_key,
        sls_cust_id,
        sls_order_dt,
        sls_ship_dt,
        sls_due_dt,
        sls_sales,
        sls_quantity,
        sls_price
    )
    SELECT
        sls_ord_num,
        sls_prd_key,
        sls_cust_id,
        CASE
            WHEN sls_order_dt = 0 OR LENGTH(TO_VARCHAR(sls_order_dt)) != 8 THEN NULL
            ELSE TRY_TO_DATE(TO_VARCHAR(sls_order_dt), 'YYYYMMDD')
        END AS sls_order_dt,
        CASE
            WHEN sls_ship_dt = 0 OR LENGTH(TO_VARCHAR(sls_ship_dt)) != 8 THEN NULL
            ELSE TRY_TO_DATE(TO_VARCHAR(sls_ship_dt), 'YYYYMMDD')
        END AS sls_ship_dt,
        CASE
            WHEN sls_due_dt = 0 OR LENGTH(TO_VARCHAR(sls_due_dt)) != 8 THEN NULL
            ELSE TRY_TO_DATE(TO_VARCHAR(sls_due_dt), 'YYYYMMDD')
        END AS sls_due_dt,
        CASE
            WHEN sls_sales IS NULL OR sls_sales <= 0 OR sls_sales != sls_quantity * ABS(sls_price)
                THEN sls_quantity * ABS(sls_price)
            ELSE sls_sales
        END AS sls_sales, -- Recalculate sales if original value is missing or incorrect
        sls_quantity,
        CASE
            WHEN sls_price IS NULL OR sls_price <= 0
                THEN sls_sales / NULLIF(sls_quantity, 0)
            ELSE sls_price -- Derive price if original value is invalid
        END AS sls_price
    FROM bronze.crm_sales_details;
    end_time := CURRENT_TIMESTAMP();
    log_msg := log_msg || '>> silver.crm_sales_details Load Duration: ' || TIMESTAMPDIFF(SECOND, start_time, end_time) || ' seconds' || CHR(10);

    log_msg := log_msg || '------------------------------------------------' || CHR(10);
    log_msg := log_msg || 'Loading ERP Tables' || CHR(10);
    log_msg := log_msg || '------------------------------------------------' || CHR(10);

    -- Loading silver.erp_cust_az12
    start_time := CURRENT_TIMESTAMP();
    TRUNCATE TABLE silver.erp_cust_az12;
    INSERT INTO silver.erp_cust_az12 (
        cid,
        bdate,
        gen
    )
    SELECT
        CASE
            WHEN cid LIKE 'NAS%' THEN SUBSTR(cid, 4) -- Remove 'NAS' prefix if present
            ELSE cid
        END AS cid,
        CASE
            WHEN bdate > CURRENT_DATE() THEN NULL
            ELSE bdate
        END AS bdate, -- Set future birthdates to NULL
        CASE
            WHEN UPPER(TRIM(gen)) IN ('F', 'FEMALE') THEN 'Female'
            WHEN UPPER(TRIM(gen)) IN ('M', 'MALE') THEN 'Male'
            ELSE 'n/a'
        END AS gen -- Normalize gender values and handle unknown cases
    FROM bronze.erp_cust_az12;
    end_time := CURRENT_TIMESTAMP();
    log_msg := log_msg || '>> silver.erp_cust_az12 Load Duration: ' || TIMESTAMPDIFF(SECOND, start_time, end_time) || ' seconds' || CHR(10);

    -- Loading silver.erp_loc_a101
    start_time := CURRENT_TIMESTAMP();
    TRUNCATE TABLE silver.erp_loc_a101;
    INSERT INTO silver.erp_loc_a101 (
        cid,
        cntry
    )
    SELECT
        REPLACE(cid, '-', '') AS cid,
        CASE
            WHEN TRIM(cntry) = 'DE' THEN 'Germany'
            WHEN TRIM(cntry) IN ('US', 'USA') THEN 'United States'
            WHEN TRIM(cntry) = '' OR cntry IS NULL THEN 'n/a'
            ELSE TRIM(cntry)
        END                   AS cntry -- Normalize and handle missing or blank country codes
    FROM bronze.erp_loc_a101;
    end_time := CURRENT_TIMESTAMP();
    log_msg := log_msg || '>> silver.erp_loc_a101 Load Duration: ' || TIMESTAMPDIFF(SECOND, start_time, end_time) || ' seconds' || CHR(10);

    -- Loading silver.erp_px_cat_g1v2
    start_time := CURRENT_TIMESTAMP();
    TRUNCATE TABLE silver.erp_px_cat_g1v2;
    INSERT INTO silver.erp_px_cat_g1v2 (
        id,
        cat,
        subcat,
        maintenance
    )
    SELECT
        id,
        cat,
        subcat,
        maintenance
    FROM bronze.erp_px_cat_g1v2;
    end_time := CURRENT_TIMESTAMP();
    log_msg := log_msg || '>> silver.erp_px_cat_g1v2 Load Duration: ' || TIMESTAMPDIFF(SECOND, start_time, end_time) || ' seconds' || CHR(10);

    batch_end_time := CURRENT_TIMESTAMP();
    log_msg := log_msg || '==========================================' || CHR(10);
    log_msg := log_msg || 'Loading Silver Layer is Completed' || CHR(10);
    log_msg := log_msg || '   - Total Load Duration: ' || TIMESTAMPDIFF(SECOND, batch_start_time, batch_end_time) || ' seconds' || CHR(10);
    log_msg := log_msg || '==========================================' || CHR(10);

    RETURN log_msg;

EXCEPTION
    WHEN OTHER THEN
        RETURN '==========================================' || CHR(10)
            || 'ERROR OCCURRED DURING LOADING SILVER LAYER' || CHR(10)
            || 'Error Message: ' || SQLERRM || CHR(10)
            || 'Error Code: ' || SQLCODE || CHR(10)
            || '==========================================';
END;
$$;

call silver.load_silver();

desc table silver.crm_prd_info;
