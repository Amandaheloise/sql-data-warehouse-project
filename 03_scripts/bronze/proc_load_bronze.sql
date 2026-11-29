/*
===============================================================================
Stored Procedure: Load Bronze Layer (Source -> Stage -> Bronze)
===============================================================================
Script Purpose:
    This stored procedure loads data into the 'bronze' schema from CSV files
    staged in Snowflake.
    It performs the following actions:
    - Creates or ensures the staging area (Stage) if needed before loading data.
    - Copies/stages CSV files into the staging area and truncates the bronze tables.
    - Uses the `COPY INTO` command to load data from the staging area into
      the bronze tables.

Parameters:
    None.
      This stored procedure does not accept any parameters or return any values.

Usage Example:
    CALL bronze.load_bronze();

Note:
    Ensure the CSV files are uploaded to the target Snowflake Stage (e.g.,
    @bronze.csv_stage) and update the stage/file paths or file format options
    to match your environment before running.
===============================================================================
*/

-- 1. Ensure the right database and schema are selected
USE DATABASE DATAWAREHOUSE; 
USE SCHEMA BRONZE;

-- 2. Create the default file format for your CSV files
CREATE OR REPLACE FILE FORMAT bronze.csv_format
    TYPE = CSV
    FIELD_DELIMITER = ','
    SKIP_HEADER = 1
    FIELD_OPTIONALLY_ENCLOSED_BY = '"'
    NULL_IF = ('NULL', 'null', '');

-- 3. Create the internal staging area using this file format
CREATE OR REPLACE STAGE bronze.csv_stage
    FILE_FORMAT = bronze.csv_format;

    
-- 4. Create stored procedure to load Bronze tables from stage

CREATE OR REPLACE PROCEDURE bronze.load_bronze()
RETURNS VARCHAR
LANGUAGE SQL
AS
$$
BEGIN
copy into CRM_CUST_INFO
from @"DATAWAREHOUSE"."BRONZE"."CSV_STAGE"
files = ( 'cust_info.csv')
file_format = ( format_name=bronze.csv_format );

copy into CRM_PRD_INFO
from @"DATAWAREHOUSE"."BRONZE"."CSV_STAGE"
files = ( 'prd_info.csv')
file_format = ( format_name=bronze.csv_format );

copy into CRM_SALES_DETAILS
from @"DATAWAREHOUSE"."BRONZE"."CSV_STAGE"
files = ( 'sales_details.csv')
file_format = ( format_name=bronze.csv_format );

copy into CRM_SALES_DETAILS
from @"DATAWAREHOUSE"."BRONZE"."CSV_STAGE"
files = ( 'sales_details.csv')
file_format = ( format_name=bronze.csv_format );

copy into ERP_CUST_AZ12
from @"DATAWAREHOUSE"."BRONZE"."CSV_STAGE"
files = ( 'CUST_AZ12.csv')
file_format = ( format_name=bronze.csv_format );

copy into ERP_LOC_A101
from @"DATAWAREHOUSE"."BRONZE"."CSV_STAGE"
files = ( 'LOC_A101.csv')
file_format = ( format_name=bronze.csv_format );

copy into ERP_PX_CAT_G1V2
from @"DATAWAREHOUSE"."BRONZE"."CSV_STAGE"
files = ( 'PX_CAT_G1V2.csv')
file_format = ( format_name=bronze.csv_format );

RETURN 'Bronze layer loaded successfully.';
END;
$$;


--If you want execute the procedure
CALL bronze.load_bronze();
