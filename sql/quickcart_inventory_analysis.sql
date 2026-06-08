-- QuickCart Grocery Inventory SQL Analysis Project
-- Database: MySQL 8.0+
--
-- How to use this file in MySQL Workbench:
-- 1. Run the database and raw table setup section.
-- 2. Import data/quickcart_inventory.csv into inventory_raw using Table Data Import Wizard.
-- 3. Run the exploration, cleaning, and analysis queries.

DROP DATABASE IF EXISTS quickcart;
CREATE DATABASE quickcart;
USE quickcart;

-- 1. Raw table
-- Import the CSV into this table first. Keeping raw columns as VARCHAR makes it
-- easier to inspect messy values before type conversion.
CREATE TABLE inventory_raw (
    sku_id VARCHAR(20),
    category VARCHAR(120),
    product_name VARCHAR(200),
    mrp_paise VARCHAR(20),
    discount_percent VARCHAR(20),
    selling_price_paise VARCHAR(20),
    available_quantity VARCHAR(20),
    weight_g VARCHAR(20),
    out_of_stock VARCHAR(10),
    pack_quantity VARCHAR(20),
    supplier_city VARCHAR(80),
    shelf_life_days VARCHAR(20),
    item_rating VARCHAR(20)
);

-- Optional import command if LOCAL INFILE is enabled in your MySQL setup.
-- Update the file path if your project folder is in a different location.
--
-- LOAD DATA LOCAL INFILE '/Users/mriduldaga/Downloads/SQL Project/QuickCart-Grocery-SQL-Analysis-Project/data/quickcart_inventory.csv'
-- INTO TABLE inventory_raw
-- FIELDS TERMINATED BY ',' ENCLOSED BY '"'
-- LINES TERMINATED BY '\n'
-- IGNORE 1 ROWS;

-- 2. Raw data exploration

-- Total number of rows loaded
SELECT COUNT(*) AS total_rows
FROM inventory_raw;

-- Preview the dataset
SELECT *
FROM inventory_raw
LIMIT 10;

-- Check for missing values in important columns
SELECT *
FROM inventory_raw
WHERE sku_id IS NULL
   OR category IS NULL
   OR product_name IS NULL
   OR mrp_paise IS NULL
   OR selling_price_paise IS NULL
   OR available_quantity IS NULL
   OR out_of_stock IS NULL;

-- Distinct categories
SELECT DISTINCT category
FROM inventory_raw
ORDER BY category;

-- Stock flag distribution before cleaning
SELECT out_of_stock, COUNT(*) AS sku_count
FROM inventory_raw
GROUP BY out_of_stock
ORDER BY sku_count DESC;

-- 3. Cleaned analysis table

DROP TABLE IF EXISTS inventory_clean;

CREATE TABLE inventory_clean (
    sku_id VARCHAR(20) PRIMARY KEY,
    category VARCHAR(120),
    product_name VARCHAR(200),
    mrp DECIMAL(10,2),
    discount_percent DECIMAL(5,2),
    selling_price DECIMAL(10,2),
    available_quantity INT,
    weight_g INT,
    out_of_stock BOOLEAN,
    pack_quantity INT,
    supplier_city VARCHAR(80),
    shelf_life_days INT,
    item_rating DECIMAL(3,1)
);

INSERT INTO inventory_clean (
    sku_id,
    category,
    product_name,
    mrp,
    discount_percent,
    selling_price,
    available_quantity,
    weight_g,
    out_of_stock,
    pack_quantity,
    supplier_city,
    shelf_life_days,
    item_rating
)
SELECT
    TRIM(sku_id) AS sku_id,
    TRIM(category) AS category,
    TRIM(product_name) AS product_name,
    ROUND(CAST(mrp_paise AS DECIMAL(10,2)) / 100.0, 2) AS mrp,
    CAST(discount_percent AS DECIMAL(5,2)) AS discount_percent,
    ROUND(CAST(selling_price_paise AS DECIMAL(10,2)) / 100.0, 2) AS selling_price,
    CAST(available_quantity AS UNSIGNED) AS available_quantity,
    CAST(weight_g AS UNSIGNED) AS weight_g,
    CASE
        WHEN LOWER(TRIM(out_of_stock)) = 'true' THEN TRUE
        ELSE FALSE
    END AS out_of_stock,
    CAST(pack_quantity AS UNSIGNED) AS pack_quantity,
    TRIM(supplier_city) AS supplier_city,
    CAST(shelf_life_days AS UNSIGNED) AS shelf_life_days,
    CAST(item_rating AS DECIMAL(3,1)) AS item_rating
FROM inventory_raw
WHERE sku_id IS NOT NULL
  AND product_name IS NOT NULL
  AND category IS NOT NULL
  AND CAST(mrp_paise AS DECIMAL(10,2)) > 0
  AND CAST(selling_price_paise AS DECIMAL(10,2)) > 0;

-- Confirm cleaned row count
SELECT COUNT(*) AS cleaned_rows
FROM inventory_clean;

-- Check if any selling price is greater than MRP
SELECT *
FROM inventory_clean
WHERE selling_price > mrp;

-- Check discount calculation differences greater than Rs. 1
SELECT
    sku_id,
    product_name,
    mrp,
    discount_percent,
    selling_price,
    ROUND(mrp - (mrp * discount_percent / 100), 2) AS expected_selling_price
FROM inventory_clean
WHERE ABS(selling_price - ROUND(mrp - (mrp * discount_percent / 100), 2)) > 1
ORDER BY ABS(selling_price - ROUND(mrp - (mrp * discount_percent / 100), 2)) DESC;

-- 4. Business analysis

-- Q1. How many SKUs and categories does QuickCart have?
SELECT
    COUNT(*) AS total_skus,
    COUNT(DISTINCT category) AS total_categories,
    COUNT(DISTINCT supplier_city) AS supplier_cities
FROM inventory_clean;

-- Q2. Which categories have the most listed SKUs?
SELECT
    category,
    COUNT(*) AS sku_count
FROM inventory_clean
GROUP BY category
ORDER BY sku_count DESC;

-- Q3. What is the in-stock vs out-of-stock split?
SELECT
    stock_status,
    sku_count,
    ROUND(sku_count * 100.0 / SUM(sku_count) OVER (), 2) AS percentage_share
FROM (
    SELECT
        CASE WHEN out_of_stock = TRUE THEN 'Out of stock' ELSE 'In stock' END AS stock_status,
        COUNT(*) AS sku_count
    FROM inventory_clean
    GROUP BY out_of_stock
) AS stock_summary
ORDER BY sku_count DESC;

-- Q4. Which categories have the highest stockout rate?
WITH category_stock AS (
    SELECT
        category,
        COUNT(*) AS total_skus,
        SUM(CASE WHEN out_of_stock = TRUE THEN 1 ELSE 0 END) AS out_of_stock_skus
    FROM inventory_clean
    GROUP BY category
)
SELECT
    category,
    total_skus,
    out_of_stock_skus,
    ROUND(out_of_stock_skus * 100.0 / total_skus, 2) AS stockout_rate
FROM category_stock
ORDER BY stockout_rate DESC, out_of_stock_skus DESC;

-- Q5. What are the top 10 best discount deals currently in stock?
SELECT
    product_name,
    category,
    mrp,
    selling_price,
    discount_percent
FROM inventory_clean
WHERE out_of_stock = FALSE
ORDER BY discount_percent DESC, mrp DESC
LIMIT 10;

-- Q6. Which high-MRP products are out of stock?
SELECT
    product_name,
    category,
    mrp,
    supplier_city
FROM inventory_clean
WHERE out_of_stock = TRUE
  AND mrp >= 500
ORDER BY mrp DESC;

-- Q7. What is the estimated inventory value by category?
SELECT
    category,
    ROUND(SUM(selling_price * available_quantity), 2) AS estimated_inventory_value
FROM inventory_clean
WHERE out_of_stock = FALSE
GROUP BY category
ORDER BY estimated_inventory_value DESC;

-- Q8. Which supplier cities hold the highest inventory value?
SELECT
    supplier_city,
    COUNT(*) AS total_skus,
    ROUND(SUM(selling_price * available_quantity), 2) AS estimated_inventory_value
FROM inventory_clean
WHERE out_of_stock = FALSE
GROUP BY supplier_city
ORDER BY estimated_inventory_value DESC;

-- Q9. Which products have multiple SKU variants?
SELECT
    product_name,
    category,
    COUNT(*) AS variant_count,
    MIN(weight_g) AS smallest_weight_g,
    MAX(weight_g) AS largest_weight_g,
    MIN(selling_price) AS lowest_price,
    MAX(selling_price) AS highest_price
FROM inventory_clean
GROUP BY product_name, category
HAVING COUNT(*) > 1
ORDER BY variant_count DESC, product_name;

-- Q10. Which products offer the best price per 100 grams?
SELECT
    product_name,
    category,
    weight_g,
    selling_price,
    ROUND((selling_price / weight_g) * 100, 2) AS price_per_100g
FROM inventory_clean
WHERE weight_g >= 100
  AND out_of_stock = FALSE
ORDER BY price_per_100g ASC
LIMIT 15;

-- Q11. Group products by weight size.
SELECT
    CASE
        WHEN weight_g < 250 THEN 'Small pack'
        WHEN weight_g < 1000 THEN 'Medium pack'
        WHEN weight_g < 5000 THEN 'Family pack'
        ELSE 'Bulk pack'
    END AS weight_bucket,
    COUNT(*) AS sku_count,
    ROUND(AVG(selling_price), 2) AS avg_selling_price
FROM inventory_clean
GROUP BY weight_bucket
ORDER BY sku_count DESC;

-- Q12. Which low-stock products should be prioritized for restocking?
SELECT
    product_name,
    category,
    supplier_city,
    available_quantity,
    selling_price,
    ROUND(selling_price * available_quantity, 2) AS current_stock_value
FROM inventory_clean
WHERE out_of_stock = FALSE
  AND available_quantity BETWEEN 1 AND 5
ORDER BY available_quantity ASC, selling_price DESC
LIMIT 25;

-- Q13. Which categories have short shelf-life risk?
SELECT
    category,
    COUNT(*) AS sku_count,
    ROUND(AVG(shelf_life_days), 1) AS avg_shelf_life_days,
    SUM(CASE WHEN shelf_life_days <= 7 THEN 1 ELSE 0 END) AS short_shelf_life_skus
FROM inventory_clean
GROUP BY category
ORDER BY short_shelf_life_skus DESC, avg_shelf_life_days ASC;

-- Q14. Rank products by discount inside each category.
WITH ranked_discounts AS (
    SELECT
        category,
        product_name,
        mrp,
        selling_price,
        discount_percent,
        RANK() OVER (
            PARTITION BY category
            ORDER BY discount_percent DESC, selling_price DESC
        ) AS discount_rank
    FROM inventory_clean
    WHERE out_of_stock = FALSE
)
SELECT *
FROM ranked_discounts
WHERE discount_rank <= 3
ORDER BY category, discount_rank;

-- Q15. Which categories combine high rating and strong discounts?
SELECT
    category,
    COUNT(*) AS sku_count,
    ROUND(AVG(item_rating), 2) AS avg_rating,
    ROUND(AVG(discount_percent), 2) AS avg_discount
FROM inventory_clean
GROUP BY category
HAVING COUNT(*) >= 10
ORDER BY avg_rating DESC, avg_discount DESC;
