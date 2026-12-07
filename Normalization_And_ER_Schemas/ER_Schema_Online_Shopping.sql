-- Topic: ER-to-Relational Mapping — Online Shopping Platform
-- Concepts: Strong and Weak Entities, 1:N and M:N Mapping, Historical Price Snapshot,
--           ALTER, Multi-Table Stock UPDATE, Upsert Restock Merge, Cascade DELETE

CREATE DATABASE IF NOT EXISTS uni_mysql_er_shopping;
USE uni_mysql_er_shopping;

DROP TABLE IF EXISTS restock_batch;
DROP TABLE IF EXISTS order_items;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS products;
DROP TABLE IF EXISTS categories;
DROP TABLE IF EXISTS customer_addresses;
DROP TABLE IF EXISTS customers;

-- 1. Strong Entities: customers, categories, products, orders
CREATE TABLE customers (
    cust_id INT PRIMARY KEY,
    full_name VARCHAR(60) NOT NULL,
    email VARCHAR(100) NOT NULL UNIQUE,
    joined_on DATE NOT NULL
) ENGINE=InnoDB;

-- 2. Weak Entity: customer_addresses (owner cust_id + partial key addr_seq)
CREATE TABLE customer_addresses (
    cust_id INT NOT NULL,
    addr_seq TINYINT NOT NULL,
    city VARCHAR(40) NOT NULL,
    pincode CHAR(6) NOT NULL,
    is_default BOOLEAN NOT NULL DEFAULT FALSE,
    PRIMARY KEY (cust_id, addr_seq),
    CONSTRAINT fk_addr_cust
        FOREIGN KEY (cust_id) REFERENCES customers(cust_id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE categories (
    category_id INT PRIMARY KEY,
    category_name VARCHAR(40) NOT NULL UNIQUE
) ENGINE=InnoDB;

CREATE TABLE products (
    product_id INT PRIMARY KEY,
    product_name VARCHAR(60) NOT NULL,
    category_id INT NOT NULL,
    unit_price DECIMAL(10, 2) NOT NULL,
    stock_qty INT NOT NULL,
    CONSTRAINT chk_prod_stock CHECK (stock_qty >= 0),
    CONSTRAINT fk_prod_cat
        FOREIGN KEY (category_id) REFERENCES categories(category_id)
        ON UPDATE CASCADE
) ENGINE=InnoDB;

CREATE TABLE orders (
    order_id INT PRIMARY KEY,
    cust_id INT NOT NULL,
    order_date DATE NOT NULL,
    order_status ENUM('PLACED', 'SHIPPED', 'DELIVERED', 'CANCELLED') NOT NULL DEFAULT 'PLACED',
    CONSTRAINT fk_ord_cust
        FOREIGN KEY (cust_id) REFERENCES customers(cust_id)
        ON DELETE RESTRICT
) ENGINE=InnoDB;

-- 3. M:N Junction Entity: order_items (captures price snapshot at time of sale)
CREATE TABLE order_items (
    order_id INT NOT NULL,
    product_id INT NOT NULL,
    quantity INT NOT NULL,
    unit_price_at_sale DECIMAL(10, 2) NOT NULL,
    PRIMARY KEY (order_id, product_id),
    CONSTRAINT chk_oi_qty CHECK (quantity > 0),
    CONSTRAINT fk_oi_order
        FOREIGN KEY (order_id) REFERENCES orders(order_id)
        ON DELETE CASCADE,
    CONSTRAINT fk_oi_prod
        FOREIGN KEY (product_id) REFERENCES products(product_id)
        ON DELETE RESTRICT
) ENGINE=InnoDB;

-- 4. Seed 5-6 sample records per table
INSERT INTO customers VALUES
    (1, 'Aarav Kulkarni', 'aarav@shop.in', '2025-06-10'),
    (2, 'Sneha Patil', 'sneha@shop.in', '2025-08-14'),
    (3, 'Rohan Deshmukh', 'rohan@shop.in', '2025-09-20'),
    (4, 'Kavya Nair', 'kavya@shop.in', '2026-01-05'),
    (5, 'Siddharth Verma', 'siddharth@shop.in', '2026-03-18');

INSERT INTO customer_addresses VALUES
    (1, 1, 'Pune', '411044', TRUE),
    (1, 2, 'Mumbai', '400001', FALSE),
    (2, 1, 'Pune', '411001', TRUE),
    (3, 1, 'Nagpur', '440001', TRUE),
    (4, 1, 'Bengaluru', '560001', TRUE),
    (5, 1, 'Nashik', '422001', TRUE);

INSERT INTO categories VALUES
    (10, 'Peripherals'),
    (20, 'Displays'),
    (30, 'Storage'),
    (40, 'Accessories'),
    (50, 'Networking');

INSERT INTO products VALUES
    (101, 'Mechanical Keyboard', 10, 6200.00, 30),
    (102, 'Wireless Mouse', 10, 2100.00, 45),
    (103, '27-Inch IPS Monitor', 20, 18500.00, 12),
    (104, '1TB NVMe SSD', 30, 7400.00, 25),
    (105, 'USB-C Hub', 40, 1800.00, 40),
    (106, 'Wi-Fi 6 Router', 50, 4900.00, 18);

INSERT INTO orders VALUES
    (5001, 1, '2026-11-01', 'DELIVERED'),
    (5002, 2, '2026-11-03', 'SHIPPED'),
    (5003, 3, '2026-11-04', 'PLACED'),
    (5004, 4, '2026-11-05', 'CANCELLED'),
    (5005, 1, '2026-11-07', 'DELIVERED'),
    (5006, 5, '2026-11-09', 'PLACED');

INSERT INTO order_items VALUES
    (5001, 101, 1, 6200.00),
    (5001, 102, 2, 2100.00),
    (5002, 103, 1, 18500.00),
    (5003, 104, 2, 7400.00),
    (5004, 105, 3, 1800.00),
    (5005, 106, 1, 4900.00);

-- 5. Schema evolution via ALTER and multi-table stock deduction for active orders
ALTER TABLE products
    ADD COLUMN discount_pct DECIMAL(4, 2) NOT NULL DEFAULT 0.00;

UPDATE products p
INNER JOIN (
    SELECT oi.product_id, SUM(oi.quantity) AS sold_qty
    FROM order_items oi
    INNER JOIN orders o ON oi.order_id = o.order_id
    WHERE o.order_status <> 'CANCELLED'
    GROUP BY oi.product_id
) AS fulfilled ON p.product_id = fulfilled.product_id
SET p.stock_qty = p.stock_qty - fulfilled.sold_qty;

-- 6. Merge incoming warehouse restock batch via Upsert (new + existing SKUs)
CREATE TABLE restock_batch (
    product_id INT PRIMARY KEY,
    product_name VARCHAR(60) NOT NULL,
    category_id INT NOT NULL,
    unit_price DECIMAL(10, 2) NOT NULL,
    added_qty INT NOT NULL
) ENGINE=InnoDB;

INSERT INTO restock_batch VALUES
    (103, '27-Inch IPS Monitor', 20, 18900.00, 10),
    (104, '1TB NVMe SSD', 30, 7200.00, 15),
    (107, 'Cat6 Ethernet Cable', 50, 450.00, 60);

INSERT INTO products (product_id, product_name, category_id, unit_price, stock_qty)
SELECT rb.product_id, rb.product_name, rb.category_id, rb.unit_price, rb.added_qty
FROM restock_batch rb
ON DUPLICATE KEY UPDATE
    unit_price = rb.unit_price,
    stock_qty = products.stock_qty + rb.added_qty;

-- 7. Delete cancelled orders (cascades automatically to order_items) and drop staging batch
DELETE FROM orders WHERE order_status = 'CANCELLED';
DROP TABLE IF EXISTS restock_batch;

-- 8. Reporting query: total revenue by category
SELECT
    cat.category_name,
    COUNT(DISTINCT oi.order_id) AS order_count,
    SUM(oi.quantity) AS units_sold,
    SUM(oi.quantity * oi.unit_price_at_sale) AS gross_revenue
FROM categories cat
INNER JOIN products p ON cat.category_id = p.category_id
INNER JOIN order_items oi ON p.product_id = oi.product_id
GROUP BY cat.category_name
ORDER BY gross_revenue DESC;
