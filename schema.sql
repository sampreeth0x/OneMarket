CREATE DATABASE IF NOT EXISTS shop;
USE shop;

CREATE TABLE users (
  id INT AUTO_INCREMENT PRIMARY KEY,
  username VARCHAR(50) UNIQUE,
  password VARCHAR(50),
  full_name VARCHAR(100),
  email VARCHAR(100),
  phone VARCHAR(20),
  address VARCHAR(200),
  role VARCHAR(20) DEFAULT 'customer'
);
INSERT INTO users (username,password,full_name,email,phone,address,role) VALUES
('admin','admin123','Site Administrator','admin@shop.local','+91-9800000001','Admin Street 1','admin'),
('sam','password','Sam Anderson','sam@mail.com','+91-9800000002','Hill Road 5','customer'),
('priya','priya123','Priya Sharma','priya@mail.com','+91-9800000003','Park Lane 9','customer'),
('guest','guest','Guest User','guest@mail.com','+91-9800000000','Nowhere 0','customer');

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
-- Electronics (1)
('AeroBook Pro 15','A fast 15-inch laptop with a brilliant IPS display, all-day battery life, and a backlit keyboard. Perfect for work, study, and streaming on the go.',999.99,'laptop.jpg',1),
('Glide Wireless Mouse','An ergonomic wireless mouse with silent clicks, a precision optical sensor, and up to 18 months of battery on a single AA. Comfortable for hours of use.',19.99,'wireless-mouse.jpg',1),
('TactileX Mechanical Keyboard','A compact mechanical keyboard with hot-swappable switches, per-key RGB lighting, and a sturdy aluminium frame. Satisfying tactile feedback for typing and gaming.',49.99,'mechanical-keyboard.jpg',1),
('Aura Over-Ear Headphones','Active noise-cancelling over-ear headphones with deep bass, plush memory-foam cushions, and 40 hours of playback. Foldable for travel.',89.99,'headphones.jpg',1),
('PulseFit Smartwatch','A slim smartwatch with heart-rate and SpO2 tracking, sleep insights, 100+ workout modes, and a 7-day battery. 1.4" AMOLED touchscreen.',129.99,'smartwatch.jpg',1),
-- Books (2)
('Python Programming','Learn to code from scratch with hands-on projects, clear examples, and exercises that take you from basics to building real apps.',29.99,'python-book.jpg',2),
('The Midnight Mystery','A gripping thriller that follows a small-town detective racing to uncover a decades-old secret before the past catches up with her. Hard to put down.',14.99,'mystery-novel.jpg',2),
('Home Cooking','120 simple, comforting recipes for everyday meals, from one-pot dinners to quick weeknight desserts. Beautifully photographed and beginner-friendly.',24.99,'cookbook.jpg',2),
('Bedtime Stories','A collection of 30 gentle illustrated tales for young children, perfect for winding down at night and sparking imaginations before sleep.',12.99,'childrens-book.jpg',2),
-- Clothing (3)
('Classic Cotton T-Shirt','A soft, breathable 100% cotton tee with a regular fit that layers well. Pre-shrunk fabric that keeps its shape wash after wash.',14.99,'tshirt.jpg',3),
('Slim Denim Jeans','Stretch mid-rise denim with a slim leg and a classic five-pocket design. Comfortable enough for all day, smart enough for evenings out.',39.99,'denim-jeans.jpg',3),
('Stride Running Sneakers','Lightweight knit sneakers with cushioned soles and breathable uppers, built for daily runs, walks, and everything in between.',59.99,'sneakers.jpg',3),
('Fleece Pullover Hoodie','A cosy fleece-lined hoodie with a relaxed fit, kangaroo pocket, and ribbed cuffs. Your go-to layer for chilly mornings and cool evenings.',34.99,'hoodie.jpg',3),
-- Home (4)
('Ceramic Coffee Mug','A 350ml stoneware mug with a matte glaze and a comfortable handle. Microwave and dishwasher safe, perfect for your morning brew.',9.99,'coffee-mug.jpg',4),
('Modern Table Lamp','A minimalist LED table lamp with three brightness levels and a warm, flicker-free glow. Touch-controlled with a sleek matte finish.',44.99,'table-lamp.jpg',4),
('Cotton Bed Sheet Set','A breathable 100% cotton percale sheet set for one, with a crisp, cool feel. Includes a fitted sheet, flat sheet, and pillowcase.',29.99,'bed-sheet.jpg',4),
('Digital Air Fryer','A 5-litre digital air fryer with 8 presets, a removable non-stick basket, and rapid hot-air circulation for crispy food with little to no oil.',79.99,'air-fryer.jpg',4),
-- Toys (5)
('Velocity RC Car','A fast remote-control car with a 2.4GHz controller, rugged off-road tyres, and up to 40 km/h top speed. Recharges via USB in 90 minutes.',24.99,'rc-car.jpg',5),
('Building Blocks (500pc)','A 500-piece creative building block set with vibrant colours and a sturdy storage box. Sparks open-ended play and problem-solving for ages 6+.',19.99,'building-blocks.jpg',5),
('Cuddly Teddy Bear','A soft, huggable 30cm teddy bear with embroidered eyes and recycled stuffing. Machine-washable and safe from birth. A forever friend.',16.99,'teddy-bear.jpg',5);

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
(2,49.98,'Delivered','Hill Road 5'),
(2,89.99,'Shipped','Hill Road 5'),
(2,129.99,'Processing','Hill Road 5'),
(3,39.98,'Delivered','Park Lane 9');