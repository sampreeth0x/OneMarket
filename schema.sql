CREATE DATABASE IF NOT EXISTS shop;
USE shop;

CREATE TABLE users (
  id INT AUTO_INCREMENT PRIMARY KEY,
  username VARCHAR(50) UNIQUE,
  password VARCHAR(50),
  email VARCHAR(100),
  address VARCHAR(200),
  role VARCHAR(20) DEFAULT 'customer'
);
INSERT INTO users (username,password,email,address,role) VALUES
('admin','admin123','admin@shop.local','Admin Street 1','admin'),
('sam','password','sam@mail.com','Hill Road 5','customer'),
('priya','priya123','priya@mail.com','Park Lane 9','customer'),
('guest','guest','guest@mail.com','Nowhere 0','customer');

CREATE TABLE categories (
  id INT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(50)
);
INSERT INTO categories (name) VALUES
('Electronics'),('Books'),('Clothing'),('Home'),('Toys');

CREATE TABLE products (
  id INT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(100),
  description TEXT,
  price DECIMAL(10,2),
  image VARCHAR(200),
  category_id INT
);
INSERT INTO products (name,description,price,image,category_id) VALUES
('Laptop','Fast 15-inch laptop.',999.99,'laptop.jpg',1),
('Wireless Mouse','Ergonomic mouse.',19.99,'mouse.jpg',1),
('Mechanical Keyboard','RGB keyboard.',49.99,'keyboard.jpg',1),
('Headphones','Noise cancelling.',89.99,'headphones.jpg',1),
('Python Book','Learn to code.',29.99,'pythonbook.jpg',2),
('T-Shirt','Cotton tee.',14.99,'tshirt.jpg',3),
('Coffee Mug','Ceramic mug.',9.99,'mug.jpg',4),
('RC Car','Fast toy car.',24.99,'rccar.jpg',5);

CREATE TABLE cart (
  id INT AUTO_INCREMENT PRIMARY KEY,
  user_id INT,
  product_id INT,
  quantity INT DEFAULT 1
);

CREATE TABLE wishlist (
  id INT AUTO_INCREMENT PRIMARY KEY,
  user_id INT,
  product_id INT
);

CREATE TABLE orders (
  id INT AUTO_INCREMENT PRIMARY KEY,
  user_id INT,
  total DECIMAL(10,2),
  status VARCHAR(20) DEFAULT 'Processing',
  address VARCHAR(200),
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE order_items (
  id INT AUTO_INCREMENT PRIMARY KEY,
  order_id INT,
  product_id INT,
  quantity INT,
  price DECIMAL(10,2)
);

CREATE TABLE reviews (
  id INT AUTO_INCREMENT PRIMARY KEY,
  product_id INT,
  username VARCHAR(50),
  rating INT,
  comment TEXT
);

INSERT INTO orders (user_id,total,status,address) VALUES
(2,49.98,'Delivered','Hill Road 5');