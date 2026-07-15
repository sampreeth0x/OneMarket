// ============ CONFIG (portable) ============
// PHP base is derived from the current page location, so the app works whether
// served from the web root (http://localhost/) or a subfolder (http://localhost/onemarketstartup/).
const HERE = location.pathname.replace(/[^/]*$/, '');
const PHP  = HERE + 'php';
// The Node API is reverse-proxied by Apache under <HERE>api/ (e.g. /onemarketstartup/api/), so the
// browser calls it same-origin — no port 3000 is exposed. See deploy/onemarketstartup.conf
// (ProxyPass /onemarketstartup/api/ -> http://localhost:3000/api/).
// Override per-env if needed: localStorage.setItem('apiBase','https://host/onemarketstartup/api')
const API  = localStorage.getItem('apiBase') || (HERE + 'api');

// ============ AUTH ============
function headers(extra={}) {
  return Object.assign({'Content-Type':'application/json',
    'X-User-Id': localStorage.getItem('uid')||0,
    'X-Role': localStorage.getItem('role')||'customer'}, extra);
}
function setUser(u){ localStorage.setItem('uid',u.id); localStorage.setItem('role',u.role); localStorage.setItem('uname',u.username); }
function isLoggedIn(){ return !!localStorage.getItem('uid'); }
function logout(){ localStorage.clear(); location='index.html'; }

// ============ THEME ============
function initTheme(){ const t=localStorage.getItem('theme')||'light'; document.documentElement.setAttribute('data-theme',t); }
function toggleTheme(){ const cur=document.documentElement.getAttribute('data-theme'); const n=cur==='dark'?'light':'dark'; document.documentElement.setAttribute('data-theme',n); localStorage.setItem('theme',n); }
initTheme();

// ============ TOAST ============
function toast(msg){ let s=document.querySelector('.toast-stack'); if(!s){ s=document.createElement('div'); s.className='toast-stack'; document.body.appendChild(s); }
  const t=document.createElement('div'); t.className='toast'; t.textContent=msg; s.appendChild(t);
  requestAnimationFrame(()=>t.classList.add('show'));
  setTimeout(()=>{t.classList.remove('show');setTimeout(()=>t.remove(),250)},2400); }

// ============ PRODUCT VISUALS ============
// All product/hero/category photos are local files under <HERE>img/ (no external
// dependency). Each product's `image` column holds its filename (e.g. 'laptop.jpg').
// If a file is missing, the <img> onerror swaps in a premium emoji-on-gradient tile.
const EMOJI={
  'AeroBook Pro 15':'💻','Glide Wireless Mouse':'🖱️','TactileX Mechanical Keyboard':'⌨️',
  'Aura Over-Ear Headphones':'🎧','PulseFit Smartwatch':'⌚','Python Programming':'📚',
  'The Midnight Mystery':'📕','Home Cooking':'🥘','Bedtime Stories':'📖',
  'Classic Cotton T-Shirt':'👕','Slim Denim Jeans':'👖','Stride Running Sneakers':'👟',
  'Fleece Pullover Hoodie':'🧥','Ceramic Coffee Mug':'☕','Modern Table Lamp':'💡',
  'Cotton Bed Sheet Set':'🛏️','Digital Air Fryer':'🍳','Velocity RC Car':'🚗',
  'Building Blocks (500pc)':'🧱','Cuddly Teddy Bear':'🧸',
  // legacy names kept for any old rows
  'Laptop':'💻','Wireless Mouse':'🖱️','Mechanical Keyboard':'⌨️','Headphones':'🎧',
  'Python Book':'📚','T-Shirt':'👕','Coffee Mug':'☕','RC Car':'🚗'
};
const GRADS=['linear-gradient(135deg,#a1c4fd,#c2e9fb)','linear-gradient(135deg,#fbc2eb,#a6c1ee)','linear-gradient(135deg,#f6d365,#fda085)','linear-gradient(135deg,#84fab0,#8fd3f4)','linear-gradient(135deg,#ffecd2,#fcb69f)','linear-gradient(135deg,#e0c3fc,#8ec5fc)','linear-gradient(135deg,#ff9a9e,#fad0c4)','linear-gradient(135deg,#4facfe,#00f2fe)'];
function emojiFor(p){ return EMOJI[p.name]||'📦'; }
function gradFor(p){ return GRADS[(p.id*3)%(GRADS.length-1)]||GRADS[0]; }
function photoURL(p){ return HERE+'img/products/'+(p.image||p.id+'.jpg'); }
function imgHTML(p,w,h,cls){
  const size=h?(h*0.42|0):80;
  // onerror is a double-quoted attribute; inner double quotes must be &quot; so they
  // don't terminate it. The JS string inside is single-quoted.
  const fb=`<div class=&quot;emo&quot; style=&quot;height:100%;width:100%;display:flex;align-items:center;justify-content:center;font-size:${size}px;background:${gradFor(p)};box-shadow:inset 0 0 0 1px rgba(0,0,0,.04)&quot;>${emojiFor(p)}</div>`;
  return `<img src="${photoURL(p)}" loading="lazy" onerror="this.outerHTML='${fb}'" alt="${p.name}">`;
}
function starsHTML(r){ r=r||0; let s=''; for(let i=1;i<=5;i++) s+= i<=Math.round(r)?'★':'☆'; return `<span class="stars">${s}</span>`; }
function fakeRating(p){ return 3.6+((p.id*7)%14)/10; }
function fakeReviews(p){ return 24+(p.id*23)%500; }
function priceCalc(p){ const list=(p.price*1.45).toFixed(2); const off=Math.round((1-p.price/list)*100); return {list:+list,off}; }

// ============ HEADER ============
function renderHeader(active){
  const u=isLoggedIn()?localStorage.getItem('uname'):null;
  const acc=u?`Hello, ${u}`:'Hello, sign in';
  document.getElementById('site-header').innerHTML=`
  <header class="site">
    <div class="hbar">
      <span class="h-burger" onclick="toggleMobile()">☰</span>
      <a href="index.html" class="logo">🛒 OneMarket<b>Startup</b></a>
      <div class="h-loc"><span>📍</span><div><small>Deliver to</small><b>Home 560001</b></div></div>
      <div style="position:relative;flex:1">
        <div class="h-search">
          <select id="catSel"><option>All</option><option>Electronics</option><option>Books</option><option>Clothing</option></select>
          <input id="searchInput" autocomplete="off" placeholder="Search OneMarketStartup" oninput="liveSearch()" onkeydown="if(event.key==='Enter')doSearch()">
          <button onclick="doSearch()">🔍</button>
        </div>
        <div class="suggest" id="suggest"></div>
      </div>
      <nav class="h-actions">
        <button class="h-theme" title="Toggle dark mode" onclick="toggleTheme()">🌓</button>
        <div class="dd">
          <div class="h-item"><small>${acc}</small><b>Account ▾</b></div>
          <div class="dd-menu">
            ${u?`<div class="hi">Hello, ${u}</div>`:`<div class="hi">Welcome</div>`}
            <a href="login.html">${u?'Switch account':'Sign in'}</a>
            ${u?'<a href="dashboard.html">👤 Your Account</a><a href="orders.html">📦 Your Orders</a><a href="wishlist.html">♡ Wishlist</a>':''}
            <hr><a href="admin.html">⚙️ Admin Panel</a>
            ${u?'<hr><a href="#" onclick="logout();return false">Sign out</a>':''}
          </div>
        </div>
        <a href="cart.html" class="h-cart" onclick="event.preventDefault();openCart()"><span class="ico">🛒<span class="count" id="cartCount">0</span></span><b>Cart</b></a>
      </nav>
    </div>
    <div class="catbar">
      <a href="index.html">☰ All</a>
      <div class="mm-wrap" style="position:relative">
        <span class="mm">Shop by Category ▾</span>
        <div class="mega">
          <div class="col"><h4>Electronics</h4><a href="shop.html?cat=1">Laptops</a><a href="shop.html?cat=1">Mouse & Keyboard</a><a href="shop.html?cat=1">Headphones</a><a href="shop.html?cat=1">Accessories</a></div>
          <div class="col"><h4>Books</h4><a href="shop.html?cat=2">Programming</a><a href="shop.html?cat=2">Fiction</a><a href="shop.html?cat=2">Education</a><a href="shop.html?cat=2">Bestsellers</a></div>
          <div class="col"><h4>Clothing</h4><a href="shop.html?cat=3">T-Shirts</a><a href="shop.html?cat=3">Jeans</a><a href="shop.html?cat=3">Shoes</a><a href="shop.html?cat=3">Winter Wear</a></div>
          <div class="col"><h4>More</h4><a href="shop.html?cat=4">Home & Kitchen</a><a href="shop.html?cat=5">Toys</a><a href="admin.html">Today's Deals</a><a href="orders.html">Track Order</a></div>
        </div>
      </div>
      <a href="shop.html?cat=1">Electronics</a>
      <a href="shop.html?cat=2">Books</a>
      <a href="shop.html?cat=3">Clothing</a>
      <a href="shop.html?cat=4">Home</a>
      <a href="shop.html?cat=5">Toys</a>
      <a href="admin.html" style="color:#ffd86b">🔥 Today's Deals</a>
      <a href="orders.html">Track Order</a>
    </div>
  </header>
  <div class="promo-strip"><span>🚚 <b>Free delivery</b> on orders over ₹499</span><span>↩️ Easy <b>7-day returns</b></span><span>🔒 100% secure payments</span><span>⭐ Rated <b>4.8/5</b> by 50k+ shoppers</span></div>
  <div class="overlay" id="overlay" onclick="closeCart()"></div>
  <div class="drawer" id="cartDrawer">${cartDrawerHTML()}</div>`;
  updateCartCount();
}
function renderFooter(){
  document.getElementById('site-footer').innerHTML=`
  <footer class="site">
    <div class="cols">
      <div><h4>Get to Know Us</h4><a>About OneMarketStartup</a><a>Careers</a><a>Press Releases</a><a>Blog</a></div>
      <div><h4>Make Money</h4><a>Sell on OneMarketStartup</a><a>Become Affiliate</a><a>Advertise</a><a>Self-Publish</a></div>
      <div><h4>Let Us Help</h4><a>Your Account</a><a>Your Orders</a><a>Shipping Rates</a><a>Returns Centre</a></div>
      <div><h4>Payment</h4><a>Credit/Debit Cards</a><a>Net Banking</a><a>UPI / Wallet</a><a>EMI Options</a></div>
    </div>
    <div class="legal">
      🛒 OneMarketStartup · Deliberately Vulnerable Lab for Security Education
      <div class="badge-warn">⚠️ Intentionally vulnerable — run locally only, never on the public internet</div>
    </div>
  </footer>`;
}

// ============ SEARCH ============
let searchCache=null;
async function liveSearch(){
  const q=document.getElementById('searchInput').value.trim();
  const box=document.getElementById('suggest');
  if(q.length<2){ box.style.display='none'; return; }
  if(!searchCache) searchCache=await (await fetch(API+'/products')).json();
  const m=searchCache.filter(p=>p.name.toLowerCase().includes(q.toLowerCase())).slice(0,6);
  box.style.display='block';
  box.innerHTML=m.length?m.map(p=>`<div class="s" onclick="go(${p.id})">${imgHTML(p,40,40)}<b>${p.name}</b><span>₹${p.price}</span></div>`).join(''):'<div class="s" style="color:var(--muted)">No matches</div>';
}
document.addEventListener('click',e=>{ if(!e.target.closest('.h-search')&&!e.target.closest('.suggest')){ const b=document.getElementById('suggest'); if(b) b.style.display='none'; } });
function doSearch(){ const q=document.getElementById('searchInput').value; location='shop.html?q='+encodeURIComponent(q); }
function toggleMobile(){ document.body.classList.toggle('nav-open'); }

// ============ PRODUCT CARD ============
function productCard(p){
  const r=fakeRating(p), rc=fakeReviews(p), {list,off}=priceCalc(p);
  return `<div class="pcard fade">
    <div class="badge">-${off}%</div>
    <div class="wish-btn" title="Wishlist" onclick="addWish(${p.id})">♡</div>
    <div class="thumb" onclick="go(${p.id})">${imgHTML(p,400,400)}</div>
    <h3 onclick="go(${p.id})">${p.name}</h3>
    <div class="rate">${starsHTML(r)} <span class="rc">${rc}</span></div>
    <div class="pr"><span class="strike">₹${list}</span><span class="off">${off}% off</span></div>
    <div class="price">₹${p.price}</div>
    <div class="free">FREE delivery</div>
    <div class="cta">
      <button class="btn btn-yellow btn-block" onclick="addCart(${p.id})">Add to Cart</button>
      <button class="btn btn-orange btn-block" onclick="buyNow(${p.id})">Buy Now</button>
    </div>
  </div>`;
}
function go(id){ location='product.html?id='+id; }
async function addCart(id){ if(!isLoggedIn()) return location='login.html';
  await fetch(API+'/cart/add',{method:'POST',headers:headers(),body:JSON.stringify({product_id:id})});
  toast('Added to cart'); updateCartCount(); refreshDrawer(); }
async function buyNow(id){ if(!isLoggedIn()) return location='login.html';
  await fetch(API+'/cart/add',{method:'POST',headers:headers(),body:JSON.stringify({product_id:id})});
  location='checkout.html'; }
async function addWish(id){ if(!isLoggedIn()) return location='login.html';
  await fetch(API+'/wishlist/add',{method:'POST',headers:headers(),body:JSON.stringify({product_id:id})});
  toast('Added to wishlist'); }
async function updateCartCount(){
  const el=document.getElementById('cartCount'); if(!el) return;
  if(!isLoggedIn()){ el.textContent='0'; return; }
  try{ const c=await (await fetch(API+'/cart',{headers:headers()})).json(); el.textContent=Array.isArray(c)?c.length:0; }catch(e){ el.textContent='0'; }
}

// ============ CART DRAWER ============
function cartDrawerHTML(){ return `<div class="dh">🛒 Your Cart <button onclick="closeCart()" style="font-size:22px">✕</button></div><div class="db" id="drawerBody">Loading…</div><div class="df" id="drawerFoot"></div>`; }
async function refreshDrawer(){
  const body=document.getElementById('drawerBody'), foot=document.getElementById('drawerFoot');
  if(!body) return;
  if(!isLoggedIn()){ body.innerHTML='<div class="empty"><div class="big">🛒</div>Please <a href="login.html">login</a></div>'; foot.innerHTML=''; return; }
  const c=await (await fetch(API+'/cart',{headers:headers()})).json();
  if(!c.length){ body.innerHTML='<div class="empty"><div class="big">🛒</div>Your cart is empty</div>'; foot.innerHTML=`<button class="btn btn-orange btn-block" onclick="closeCart()">Browse products</button>`; return; }
  const total=c.reduce((s,i)=>s+i.price*i.quantity,0);
  body.innerHTML=c.map(i=>`<div class="drow">${imgHTML(i,60,60)}<div><div class="n">${i.name}</div><div class="p">₹${i.price} × ${i.quantity}</div></div></div>`).join('');
  foot.innerHTML=`<div style="display:flex;justify-content:space-between;margin-bottom:10px;font-weight:700"><span>Subtotal</span><span>₹${total.toFixed(2)}</span></div><button class="btn btn-orange btn-block" onclick="location='checkout.html'">Checkout →</button>`;
}
function openCart(){ document.getElementById('cartDrawer').classList.add('open'); document.getElementById('overlay').classList.add('show'); refreshDrawer(); }
function closeCart(){ document.getElementById('cartDrawer').classList.remove('open'); document.getElementById('overlay').classList.remove('show'); }