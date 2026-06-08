-- QuickCart Grocery Inventory SQL Analysis Project
-- Database: PostgreSQL

DROP SCHEMA IF EXISTS quickcart CASCADE;
CREATE SCHEMA quickcart;

-- 1. Raw table
-- Import the CSV into this table first. Keeping raw columns as text makes it
-- easier to inspect messy values before type conversion.
CREATE TABLE quickcart.inventory_raw (
    sku_id TEXT,
    category TEXT,
    product_name TEXT,
    mrp_paise TEXT,
    discount_percent TEXT,
    selling_price_paise TEXT,
    available_quantity TEXT,
    weight_g TEXT,
    out_of_stock TEXT,
    pack_quantity TEXT,
    supplier_city TEXT,
    shelf_life_days TEXT,
    item_rating TEXT
);

-- psql import command:
-- \copy quickcart.inventory_raw FROM 'data/quickcart_inventory.csv' WITH (FORMAT csv, HEADER true);

-- 2. Raw data exploration

-- Total number of rows loaded
SELECT COUNT(*) AS total_rows
FROM quickcart.inventory_raw;

-- Preview the dataset
SELECT *
FROM quickcart.inventory_raw
LIMIT 10;

-- Check for missing values in important columns
SELECT *
FROM quickcart.inventory_raw
WHERE sku_id IS NULL
   OR category IS NULL
   OR product_name IS NULL
   OR mrp_paise IS NULL
   OR selling_price_paise IS NULL
   OR available_quantity IS NULL
   OR out_of_stock IS NULL;

-- Distinct categories
SELECT DISTINCT category
FROM quickcart.inventory_raw
ORDER BY category;

-- Stock flag distribution before cleaning
SELECT out_of_stock, COUNT(*) AS sku_count
FROM quickcart.inventory_raw
GROUP BY out_of_stock
ORDER BY sku_count DESC;

-- 3. Cleaned analysis table

DROP TABLE IF EXISTS quickcart.inventory_clean;

CREATE TABLE quickcart.inventory_clean AS
SELECT
    sku_id,
    INITCAP(TRIM(category)) AS category,
    TRIM(product_name) AS product_name,
    ROUND((mrp_paise::NUMERIC / 100.0), 2) AS mrp,
    discount_percent::NUMERIC(5,2) AS discount_percent,
    ROUND((selling_price_paise::NUMERIC / 100.0), 2) AS selling_price,
    available_quantity::INTEGER AS available_quantity,
    weight_g::INTEGER AS weight_g,
    CASE
        WHEN LOWER(out_of_stock) = 'true' THEN TRUE
        ELSE FALSE
    END AS out_of_stock,
    pack_quantity::INTEGER AS pack_quantity,
    INITCAP(TRIM(supplier_city)) AS supplier_city,
    shelf_life_days::INTEGER AS shelf_life_days,
    item_rating::NUMERIC(3,1) AS item_rating
FROM quickcart.inventory_raw
WHERE sku_id IS NOT NULL
  AND product_name IS NOT NULL
  AND category IS NOT NULL
  AND mrp_paise::NUMERIC > 0
  AND selling_price_paise::NUMERIC > 0;

ALTER TABLE quickcart.inventory_clean
ADD CONSTRAINT inventory_clean_pk PRIMARY KEY (sku_id);

-- Confirm cleaned row count
SELECT COUNT(*) AS cleaned_rows
FROM quickcart.inventory_clean;

-- Check if any selling price is greater than MRP
SELECT *
FROM quickcart.inventory_clean
WHERE selling_price > mrp;

-- Check discount calculation differences greater than Rs. 1
SELECT
    sku_id,
    product_name,
    mrp,
    discount_percent,
    selling_price,
    ROUND(mrp - (mrp * discount_percent / 100), 2) AS expected_selling_price
FROM quickcart.inventory_clean
WHERE ABS(selling_price - ROUND(mrp - (mrp * discount_percent / 100), 2)) > 1
ORDER BY ABS(selling_price - ROUND(mrp - (mrp * discount_percent / 100), 2)) DESC;

-- 4. Business analysis

-- Q1. How many SKUs and categories does QuickCart have?
SELECT
    COUNT(*) AS total_skus,
    COUNT(DISTINCT category) AS total_categories,
    COUNT(DISTINCT supplier_city) AS supplier_cities
FROM quickcart.inventory_clean;

-- Q2. Which categories have the most listed SKUs?
SELECT
    category,
    COUNT(*) AS sku_count
FROM quickcart.inventory_clean
GROUP BY category
ORDER BY sku_count DESC;

-- Q3. What is the in-stock vs out-of-stock split?
SELECT
    CASE WHEN out_of_stock THEN 'Out of stock' ELSE 'In stock' END AS stock_status,
    COUNT(*) AS sku_count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS percentage_share
FROM quickcart.inventory_clean
GROUP BY out_of_stock
ORDER BY sku_count DESC;

-- Q4. Which categories have the highest stockout rate?
WITH category_stock AS (
    SELECT
        category,
        COUNT(*) AS total_skus,
        SUM(CASE WHEN out_of_stock THEN 1 ELSE 0 END) AS out_of_stock_skus
    FROM quickcart.inventory_clean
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
FROM quickcart.inventory_clean
WHERE out_of_stock = FALSE
ORDER BY discount_percent DESC, mrp DESC
LIMIT 10;

-- Q6. Which high-MRP products are out of stock?
SELECT
    product_name,
    category,
    mrp,
    supplier_city
FROM quickcart.inventory_clean
WHERE out_of_stock = TRUE
  AND mrp >= 500
ORDER BY mrp DESC;

-- Q7. What is the estimated inventory value by category?
SELECT
    category,
    ROUND(SUM(selling_price * available_quantity), 2) AS estimated_inventory_value
FROM quickcart.inventory_clean
WHERE out_of_stock = FALSE
GROUP BY category
ORDER BY estimated_inventory_value DESC;

-- Q8. Which supplier cities hold the highest inventory value?
SELECT
    supplier_city,
    COUNT(*) AS total_skus,
    ROUND(SUM(selling_price * available_quantity), 2) AS estimated_inventory_value
FROM quickcart.inventory_clean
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
FROM quickcart.inventory_clean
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
FROM quickcart.inventory_clean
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
FROM quickcart.inventory_clean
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
FROM quickcart.inventory_clean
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
FROM quickcart.inventory_clean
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
    FROM quickcart.inventory_clean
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
FROM quickcart.inventory_clean
GROUP BY category
HAVING COUNT(*) >= 10
ORDER BY avg_rating DESC, avg_discount DESC;
