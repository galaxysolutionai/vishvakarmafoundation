/* Vishwakarma Foundation — Receipt Admin App */

(function () {
  const DEMO_KEY = "vf_demo_v1";
  const CAPTCHA_LEN = 5;

  // ——— Number → words ———
  const ones = ["", "એક", "બે", "ત્રણ", "ચાર", "પાંચ", "છ", "સાત", "આઠ", "નવ",
    "દસ", "અગિયાર", "બાર", "તેર", "ચૌદ", "પંદર", "સોળ",
    "સત્તર", "અઢાર", "ઓગણીસ"];
  const tens = ["", "", "વીસ", "ત્રીસ", "ચાલીસ", "પચાસ", "સાઠ", "સિત્તેર", "એંસી", "નેવું"];

  function twoDigits(n) {
    if (n < 20) return ones[n];
    const t = Math.floor(n / 10);
    const o = n % 10;
    return (tens[t] + (o ? " " + ones[o] : "")).trim();
  }

  function toWords(num) {
    num = Math.floor(Number(num) || 0);
    if (num === 0) return "શૂન્ય પૂરા";
    if (num > 999999999) return "રકમ ખૂબ મોટી છે";
    let crore = Math.floor(num / 10000000); num %= 10000000;
    let lakh = Math.floor(num / 100000); num %= 100000;
    let thousand = Math.floor(num / 1000); num %= 1000;
    let hundred = Math.floor(num / 100);
    let rest = num % 100;
    let str = "";
    if (crore) str += twoDigits(crore) + " કરોડ ";
    if (lakh) str += twoDigits(lakh) + " લાખ ";
    if (thousand) str += twoDigits(thousand) + " હજાર ";
    if (hundred) str += ones[hundred] + " સો ";
    if (rest) str += twoDigits(rest) + " ";
    return str.trim() + " પૂરા";
  }

  function padNo(n) { return String(n).padStart(4, "0"); }

  function todayFormatted() {
    const d = new Date();
    return String(d.getDate()).padStart(2, "0") + "-" +
      String(d.getMonth() + 1).padStart(2, "0") + "-" + d.getFullYear();
  }

  function formatINR(n) {
    return "₹ " + Number(n).toLocaleString("en-IN");
  }

  function uid() {
    return "id_" + Date.now().toString(36) + "_" + Math.random().toString(36).slice(2, 8);
  }

  function el(id) { return document.getElementById(id); }

  function show(id) {
    ["viewLogin", "viewSetup", "viewApp", "viewReceipt"].forEach((v) => {
      el(v).classList.toggle("hidden", v !== id);
    });
  }

  // ——— CAPTCHA ———
  let currentCaptcha = "";

  function generateCaptcha() {
    const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
    let s = "";
    for (let i = 0; i < CAPTCHA_LEN; i++) s += chars[Math.floor(Math.random() * chars.length)];
    currentCaptcha = s;
    const box = el("captchaCode");
    if (box) box.textContent = s;
    const input = el("loginCaptcha");
    if (input) input.value = "";
    return s;
  }

  // ——— Demo store (localStorage) — same browser, shared serial ———
  function loadDemo() {
    const raw = localStorage.getItem(DEMO_KEY);
    if (raw) return JSON.parse(raw);
    return {
      users: {},
      session: null,
      nextReceiptNo: 1,
      settings: { signatureDataUrl: "", qrText: "https://vishwakarmafoundationmorbi.example", adminCaptchaSeed: "" },
      receipts: []
    };
  }

  function saveDemo(data) {
    localStorage.setItem(DEMO_KEY, JSON.stringify(data));
  }

  // ——— State ———
  let demo = loadDemo();
  let currentUser = null; // { id, email, role, permissions }
  let editingReceiptId = null;
  let db = null;
  let auth = null;
  const isDemo = !!window.USE_DEMO_MODE;

  // ——— Permissions helpers ———
  function isAdmin() {
    return currentUser && currentUser.role === "admin";
  }

  function canCreate() {
    return isAdmin() || (currentUser && currentUser.permissions && currentUser.permissions.create);
  }

  function canEdit() {
    return isAdmin() || (currentUser && currentUser.permissions && currentUser.permissions.edit);
  }

  function canDelete() {
    return isAdmin() || (currentUser && currentUser.permissions && currentUser.permissions.delete);
  }

  function canSign() {
    return isAdmin() || (currentUser && currentUser.permissions && currentUser.permissions.sign);
  }

  // ——— Auth (Demo) ———
  function demoHash(pw) {
    // simple non-crypto hash for demo only
    let h = 0;
    for (let i = 0; i < pw.length; i++) h = ((h << 5) - h) + pw.charCodeAt(i) | 0;
    return "d" + h;
  }

  async function registerAdmin(email, password) {
    email = email.trim().toLowerCase();
    if (isDemo) {
      if (Object.keys(demo.users).length > 0) throw new Error("એડમિન પહેલેથી બનેલો છે. લૉગિન કરો.");
      const id = uid();
      demo.users[id] = {
        id, email, passwordHash: demoHash(password),
        role: "admin",
        permissions: { create: true, edit: true, delete: true, sign: true }
      };
      demo.session = id;
      saveDemo(demo);
      currentUser = demo.users[id];
      return currentUser;
    }
    // Firebase first admin
    const cred = await auth.createUserWithEmailAndPassword(email, password);
    await db.collection("users").doc(cred.user.uid).set({
      email,
      role: "admin",
      permissions: { create: true, edit: true, delete: true, sign: true },
      createdAt: firebase.firestore.FieldValue.serverTimestamp()
    });
    await db.collection("counters").doc("receipts").set({ next: 1 });
    await db.collection("settings").doc("org").set({
      signatureDataUrl: "",
      qrText: "Bank: Axis Bank Morbi | A/c 925020035881131 | IFSC UTIB0000662",
      updatedAt: firebase.firestore.FieldValue.serverTimestamp()
    });
    currentUser = {
      id: cred.user.uid, email, role: "admin",
      permissions: { create: true, edit: true, delete: true, sign: true }
    };
    return currentUser;
  }

  async function login(email, password) {
    email = email.trim().toLowerCase();
    if (isDemo) {
      const user = Object.values(demo.users).find((u) => u.email === email);
      if (!user || user.passwordHash !== demoHash(password)) throw new Error("ઈમેઈલ અથવા પાસવર્ડ ખોટો છે.");
      if (user.disabled) throw new Error("એકાઉન્ટ બંધ છે. એડમિનનો સંપર્ક કરો.");
      demo.session = user.id;
      saveDemo(demo);
      currentUser = user;
      return user;
    }
    const cred = await auth.signInWithEmailAndPassword(email, password);
    const snap = await db.collection("users").doc(cred.user.uid).get();
    if (!snap.exists) throw new Error("યુઝર પ્રોફાઇલ મળી નહીં. એડમિનનો સંપર્ક કરો.");
    const data = snap.data();
    if (data.disabled) {
      await auth.signOut();
      throw new Error("એકાઉન્ટ બંધ છે.");
    }
    currentUser = {
      id: cred.user.uid,
      email: data.email,
      role: data.role,
      permissions: data.permissions || { create: true, edit: false, delete: false }
    };
    return currentUser;
  }

  async function logout() {
    if (isDemo) {
      demo.session = null;
      saveDemo(demo);
    } else if (auth) {
      await auth.signOut();
    }
    currentUser = null;
    editingReceiptId = null;
    showLogin();
  }

  async function restoreSession() {
    if (isDemo) {
      if (demo.session && demo.users[demo.session]) {
        currentUser = demo.users[demo.session];
        return true;
      }
      return false;
    }
    return new Promise((resolve) => {
      auth.onAuthStateChanged(async (user) => {
        if (!user) { resolve(false); return; }
        const snap = await db.collection("users").doc(user.uid).get();
        if (!snap.exists) { resolve(false); return; }
        const data = snap.data();
        currentUser = {
          id: user.uid,
          email: data.email,
          role: data.role,
          permissions: data.permissions || { create: true, edit: false, delete: false }
        };
        resolve(true);
      });
    });
  }

  async function hasAnyAdmin() {
    if (isDemo) return Object.values(demo.users).some((u) => u.role === "admin");
    const snap = await db.collection("users").where("role", "==", "admin").limit(1).get();
    return !snap.empty;
  }

  // ——— Shared serial (THE IMPORTANT PART) ———
  async function nextReceiptNumber() {
    if (isDemo) {
      const n = demo.nextReceiptNo || 1;
      demo.nextReceiptNo = n + 1;
      saveDemo(demo);
      return n;
    }
    const ref = db.collection("counters").doc("receipts");
    return db.runTransaction(async (tx) => {
      const doc = await tx.get(ref);
      let n = 1;
      if (doc.exists) n = doc.data().next || 1;
      tx.set(ref, { next: n + 1 }, { merge: true });
      return n;
    });
  }

  async function peekNextReceiptNumber() {
    if (isDemo) return demo.nextReceiptNo || 1;
    const doc = await db.collection("counters").doc("receipts").get();
    if (!doc.exists) return 1;
    return doc.data().next || 1;
  }

  // ——— Settings ———
  async function getSettings() {
    if (isDemo) return { ...demo.settings };
    const doc = await db.collection("settings").doc("org").get();
    return doc.exists ? doc.data() : { signatureDataUrl: "", qrText: "" };
  }

  async function saveSettings( partial) {
    if (isDemo) {
      demo.settings = { ...demo.settings, ...partial };
      saveDemo(demo);
      return demo.settings;
    }
    await db.collection("settings").doc("org").set(partial, { merge: true });
    return getSettings();
  }

  // ——— Users (admin) ———
  async function listUsers() {
    if (isDemo) return Object.values(demo.users).map(({ passwordHash, ...u }) => u);
    const snap = await db.collection("users").get();
    return snap.docs.map((d) => ({ id: d.id, ...d.data() }));
  }

  async function addસ્ટાફUser({ email, password, create, edit, delete: del, sign }) {
    email = email.trim().toLowerCase();
    if (!email || !password) throw new Error("ઈમેઈલ અને પાસવર્ડ જરૂરી છે.");
    if (isDemo) {
      if (Object.values(demo.users).some((u) => u.email === email)) {
        throw new Error("આ ઈમેઈલ પહેલેથી વપરાયેલ છે.");
      }
      const id = uid();
      demo.users[id] = {
        id, email, passwordHash: demoHash(password),
        role: "staff",
        permissions: { create: !!create, edit: !!edit, delete: !!del, sign: !!sign },
        disabled: false
      };
      saveDemo(demo);
      return demo.users[id];
    }
    // Firebase: Admin SDK needed for creating other users without switching session.
    // Workaround: store invite + staff creates account on first login via temp password set by admin.
    // Practical approach for client-only: create secondary Firebase app for user creation.
    const secondary = firebase.initializeApp(window.FIREBASE_CONFIG, "Secondary" + Date.now());
    try {
      const cred = await secondary.auth().createUserWithEmailAndPassword(email, password);
      await db.collection("users").doc(cred.user.uid).set({
        email,
        role: "staff",
        permissions: { create: !!create, edit: !!edit, delete: !!del, sign: !!sign },
        disabled: false,
        createdAt: firebase.firestore.FieldValue.serverTimestamp(),
        createdBy: currentUser.id
      });
      await secondary.auth().signOut();
      return { id: cred.user.uid, email, role: "staff" };
    } finally {
      await secondary.delete();
    }
  }

  async function updateUserPermissions(userId, permissions) {
    if (isDemo) {
      if (!demo.users[userId]) throw new Error("યુઝર મળ્યો નહીં.");
      if (demo.users[userId].role === "admin") throw new Error("એડમિનની પરવાનગી બદલી શકાતી નથી.");
      demo.users[userId].permissions = { ...permissions };
      saveDemo(demo);
      return;
    }
    await db.collection("users").doc(userId).update({ permissions });
  }

  async function changeStaffPassword(userId, newPassword) {
    if (!newPassword || newPassword.length < 6) {
      throw new Error("પાસવર્ડ ઓછામાં ઓછા ૬ અક્ષરનો હોવો જોઈએ.");
    }
    if (isDemo) {
      if (!demo.users[userId]) throw new Error("યુઝર મળ્યો નહીં.");
      if (demo.users[userId].role === "admin") {
        throw new Error("એડમિન પાસવર્ડ અહીંથી બદલી શકાતો નથી.");
      }
      demo.users[userId].passwordHash = demoHash(newPassword);
      saveDemo(demo);
      return;
    }
    throw new Error("પાસવર્ડ બદલવા માટે રીસેટ ઈમેઈલ જરૂરી છે.");
  }

  // ——— Receipts ———
  async function listReceipts() {
    if (isDemo) {
      return [...demo.receipts].sort((a, b) => Number(b.receiptNo) - Number(a.receiptNo));
    }
    const snap = await db.collection("receipts").orderBy("receiptNoNum", "desc").get();
    return snap.docs.map((d) => ({ id: d.id, ...d.data() }));
  }

  async function createReceipt(data) {
    const n = await nextReceiptNumber();
    const receipt = {
      id: uid(),
      receiptNo: padNo(n),
      receiptNoNum: n,
      date: todayFormatted(),
      name: data.name,
      village: data.village || "",
      amount: Number(data.amount),
      amountWords: toWords(data.amount),
      payMode: data.payMode,
      cheque: data.cheque || "",
      createdBy: currentUser.id,
      createdByEmail: currentUser.email,
      createdAt: new Date().toISOString()
    };
    if (isDemo) {
      demo.receipts.push(receipt);
      saveDemo(demo);
      return receipt;
    }
    const { id, ...rest } = receipt;
    const ref = await db.collection("receipts").add({
      ...rest,
      createdAt: firebase.firestore.FieldValue.serverTimestamp()
    });
    return { ...receipt, id: ref.id };
  }

  async function updateReceipt(id, data) {
    if (!canEdit()) throw new Error("સંપાદનની પરવાનગી નથી.");
    const patch = {
      name: data.name,
      village: data.village || "",
      amount: Number(data.amount),
      amountWords: toWords(data.amount),
      payMode: data.payMode,
      cheque: data.cheque || "",
      updatedAt: new Date().toISOString(),
      updatedBy: currentUser.id
    };
    if (isDemo) {
      const i = demo.receipts.findIndex((r) => r.id === id);
      if (i < 0) throw new Error("પહોંચ મળી નહીં.");
      demo.receipts[i] = { ...demo.receipts[i], ...patch };
      saveDemo(demo);
      return demo.receipts[i];
    }
    await db.collection("receipts").doc(id).update({
      ...patch,
      updatedAt: firebase.firestore.FieldValue.serverTimestamp()
    });
    const snap = await db.collection("receipts").doc(id).get();
    return { id, ...snap.data() };
  }

  async function deleteReceipt(id) {
    if (!canDelete()) throw new Error("કાઢી નાખવાની પરવાનગી નથી.");
    if (isDemo) {
      demo.receipts = demo.receipts.filter((r) => r.id !== id);
      saveDemo(demo);
      return;
    }
    await db.collection("receipts").doc(id).delete();
  }

  async function getReceipt(id) {
    if (isDemo) return demo.receipts.find((r) => r.id === id) || null;
    const snap = await db.collection("receipts").doc(id).get();
    if (!snap.exists) return null;
    return { id: snap.id, ...snap.data() };
  }

  // ——— UI ———
  function showLogin() {
    show("viewLogin");
    generateCaptcha();
    el("loginError").textContent = "";
  }

  async function showSetup() {
    show("viewSetup");
    el("setupError").textContent = "";
  }

  async function enterApp() {
    show("viewApp");
    el("userChip").textContent = currentUser.email + (isAdmin() ? " · એડમિન" : " · સ્ટાફ");
    el("btnAdmin").classList.toggle("hidden", !isAdmin());
    el("tabAdminBtn").classList.toggle("hidden", !isAdmin());
    el("tabForm").classList.toggle("hidden", !canCreate());
    el("tabSign").classList.toggle("hidden", !canSign());
    await openTab("list");
    refreshFormPreview();
  }

  async function refreshFormPreview() {
    const n = await peekNextReceiptNumber();
    el("previewReceiptNo").textContent = padNo(n);
    el("previewDate").textContent = todayFormatted();
  }

  async function openTab(name) {
    if (name === "admin" && !isAdmin()) return;
    if (name === "sign" && !canSign()) return;
    if (name === "form" && !canCreate() && !editingReceiptId) return;

    document.querySelectorAll(".tab").forEach((t) => {
      t.classList.toggle("active", t.dataset.tab === name);
    });

    const map = {
      list: "panelList",
      form: "panelForm",
      sign: "panelSign",
      admin: "panelAdmin"
    };
    document.querySelectorAll(".panel").forEach((p) => p.classList.remove("active"));
    const panel = el(map[name]);
    if (panel) panel.classList.add("active");

    if (name === "list") await renderList();
    if (name === "form") {
      if (!editingReceiptId) {
        el("entryForm").reset();
        el("formTitle").textContent = "નવી પહોંચ";
        el("formError").textContent = "";
        await refreshFormPreview();
      }
    }
    if (name === "sign") await renderSignPanel();
    if (name === "admin") await renderAdmin();
  }

  async function renderList() {
    const wrap = el("receiptList");
    const rows = await listReceipts();
    if (!rows.length) {
      wrap.innerHTML = "<p class='hint'>હજુ કોઈ પહોંચ નથી. નવા ફોર્મમાંથી બનાવો.</p>";
      return;
    }
    wrap.innerHTML = `
      <div class="table-wrap">
        <table class="data">
          <thead>
            <tr>
              <th>નં.</th>
              <th>તારીખ</th>
              <th>નામ</th>
              <th>રકમ</th>
              <th>બનાવનાર</th>
              <th>ક્રિયા</th>
            </tr>
          </thead>
          <tbody>
            ${rows.map((r) => `
              <tr>
                <td>${r.receiptNo}</td>
                <td>${r.date}</td>
                <td>${escapeHtml(r.name)}</td>
                <td>${formatINR(r.amount)}</td>
                <td>${escapeHtml(r.createdByEmail || "")}</td>
                <td>
                  <button type="button" class="btn btn-sm btn-secondary" data-view="${r.id}">જુઓ</button>
                  ${canEdit() ? `<button type="button" class="btn btn-sm btn-secondary" data-edit="${r.id}">સંપાદિત</button>` : ""}
                  ${canDelete() ? `<button type="button" class="btn btn-sm btn-danger" data-del="${r.id}">કાઢી નાખો</button>` : ""}
                </td>
              </tr>
            `).join("")}
          </tbody>
        </table>
      </div>`;

    wrap.querySelectorAll("[data-view]").forEach((b) => {
      b.addEventListener("click", () => viewReceipt(b.dataset.view));
    });
    wrap.querySelectorAll("[data-edit]").forEach((b) => {
      b.addEventListener("click", () => editReceipt(b.dataset.edit));
    });
    wrap.querySelectorAll("[data-del]").forEach((b) => {
      b.addEventListener("click", async () => {
        if (!confirm("પહોંચ " + b.dataset.del + " કાઢી નાખવી છે?")) return;
        try {
          await deleteReceipt(b.dataset.del);
          await renderList();
        } catch (err) {
          alert(err.message);
        }
      });
    });
  }

  function escapeHtml(s) {
    return String(s)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;");
  }

  async function editReceipt(id) {
    if (!canEdit()) return;
    const r = await getReceipt(id);
    if (!r) return;
    editingReceiptId = id;
    await openTab("form");
    el("formTitle").textContent = "સંપાદન પહોંચ " + r.receiptNo;
    el("previewReceiptNo").textContent = r.receiptNo;
    el("previewDate").textContent = r.date;
    el("fName").value = r.name;
    el("fVillage").value = r.village || "";
    el("fAmount").value = r.amount;
    el("fPayMode").value = r.payMode || "રોકડા";
    el("fCheque").value = r.cheque || "";
  }

  async function viewReceipt(id) {
    const r = await getReceipt(id);
    if (!r) return;
    const settings = await getSettings();
    fillReceiptView(r, settings);
    show("viewReceipt");
  }

  function fillReceiptView(r, settings) {
    el("rReceiptNo").textContent = r.receiptNo;
    el("rDate").textContent = r.date;
    el("rName").textContent = r.name;
    el("rVillage").textContent = r.village || "—";
    el("rAmount").textContent = Number(r.amount).toLocaleString("en-IN");
    el("rAmountWords").textContent = r.amountWords || toWords(r.amount);
    el("rPayMode").textContent = r.payMode || "—";
    el("rCheque").textContent = r.cheque || "—";
    el("rAmountBox").textContent = formatINR(r.amount);

    const sigImg = el("rSignature");
    const sigLine = el("rSignLine");
    if (settings.signatureDataUrl) {
      sigImg.src = settings.signatureDataUrl;
      sigImg.classList.remove("hidden");
      sigLine.classList.add("hidden");
    } else {
      sigImg.classList.add("hidden");
      sigLine.classList.remove("hidden");
    }

  }

  // ——— Signature pad ———
  let sigDrawing = false;
  let sigPadReady = false;

  function initSigPad() {
    if (sigPadReady) return;
    const canvas = el("sigPad");
    if (!canvas) return;
    const ctx = canvas.getContext("2d");
    ctx.lineWidth = 2.5;
    ctx.lineCap = "round";
    ctx.strokeStyle = "#1a2a32";

    function pos(e) {
      const rect = canvas.getBoundingClientRect();
      const scaleX = canvas.width / rect.width;
      const scaleY = canvas.height / rect.height;
      const src = e.touches && e.touches[0] ? e.touches[0] : e;
      return {
        x: (src.clientX - rect.left) * scaleX,
        y: (src.clientY - rect.top) * scaleY
      };
    }

    function start(e) {
      e.preventDefault();
      sigDrawing = true;
      const p = pos(e);
      ctx.beginPath();
      ctx.moveTo(p.x, p.y);
    }
    function move(e) {
      if (!sigDrawing) return;
      e.preventDefault();
      const p = pos(e);
      ctx.lineTo(p.x, p.y);
      ctx.stroke();
    }
    function end(e) {
      if (!sigDrawing) return;
      e.preventDefault();
      sigDrawing = false;
    }

    canvas.addEventListener("mousedown", start);
    canvas.addEventListener("mousemove", move);
    canvas.addEventListener("mouseup", end);
    canvas.addEventListener("mouseleave", end);
    canvas.addEventListener("touchstart", start, { passive: false });
    canvas.addEventListener("touchmove", move, { passive: false });
    canvas.addEventListener("touchend", end);
    sigPadReady = true;
  }

  function clearSigPad() {
    const canvas = el("sigPad");
    if (!canvas) return;
    const ctx = canvas.getContext("2d");
    ctx.clearRect(0, 0, canvas.width, canvas.height);
  }

  function isSigPadEmpty() {
    const canvas = el("sigPad");
    const ctx = canvas.getContext("2d");
    const data = ctx.getImageData(0, 0, canvas.width, canvas.height).data;
    for (let i = 3; i < data.length; i += 4) {
      if (data[i] !== 0) return false;
    }
    return true;
  }

  async function renderSignPanel() {
    if (!canSign()) return;
    initSigPad();
    const settings = await getSettings();
    const prev = el("sigSavedPreview");
    if (settings.signatureDataUrl) {
      prev.src = settings.signatureDataUrl;
      prev.classList.remove("hidden");
    } else {
      prev.classList.add("hidden");
      prev.removeAttribute("src");
    }
    el("signMsg").textContent = "";
  }

  async function renderAdmin() {
    if (!isAdmin()) return;
    const settings = await getSettings();
    el("adminQrText").value = settings.qrText || "";
    renderAdminQrPreview(settings.qrText || "");
    await renderUsersTable();
    el("adminNextNo").textContent = padNo(await peekNextReceiptNumber());
  }

  function renderAdminQrPreview(text) {
    const box = el("adminQrPreview");
    box.innerHTML = "";
    if (!text || !window.QRCode) return;
    QRCode.toCanvas(text, { width: 140, margin: 1 }, (err, canvas) => {
      if (!err) box.appendChild(canvas);
    });
  }

  async function renderUsersTable() {
    const users = await listUsers();
    const wrap = el("usersTable");
    wrap.innerHTML = `
      <div class="table-wrap">
        <table class="data">
          <thead>
            <tr>
              <th>ઈમેઈલ</th>
              <th>ભૂમિકા</th>
              <th>બનાવો</th>
              <th>સંપાદન</th>
              <th>કાઢો</th>
              <th>સહી</th>
              <th></th>
            </tr>
          </thead>
          <tbody>
            ${users.map((u) => `
              <tr data-uid="${u.id}">
                <td>${escapeHtml(u.email)}</td>
                <td><span class="badge ${u.role === "admin" ? "admin" : ""}">${u.role === "admin" ? "એડમિન" : "સ્ટાફ"}</span></td>
                <td>${u.role === "admin" ? "✓" : `<input type="checkbox" data-p="create" ${u.permissions?.create ? "checked" : ""}>`}</td>
                <td>${u.role === "admin" ? "✓" : `<input type="checkbox" data-p="edit" ${u.permissions?.edit ? "checked" : ""}>`}</td>
                <td>${u.role === "admin" ? "✓" : `<input type="checkbox" data-p="delete" ${u.permissions?.delete ? "checked" : ""}>`}</td>
                <td>${u.role === "admin" ? "✓" : `<input type="checkbox" data-p="sign" ${u.permissions?.sign ? "checked" : ""}>`}</td>
                <td>${u.role === "admin" ? "" : `
                  <button type="button" class="btn btn-sm btn-primary" data-save-perm="${u.id}">સાચવો</button>
                  <button type="button" class="btn btn-sm btn-secondary" data-pwd="${u.id}" data-email="${escapeHtml(u.email)}">પાસવર્ડ</button>
                `}</td>
              </tr>
            `).join("")}
          </tbody>
        </table>
      </div>`;

    wrap.querySelectorAll("[data-save-perm]").forEach((btn) => {
      btn.addEventListener("click", async () => {
        const tr = btn.closest("tr");
        const permissions = {
          create: tr.querySelector('[data-p="create"]').checked,
          edit: tr.querySelector('[data-p="edit"]').checked,
          delete: tr.querySelector('[data-p="delete"]').checked,
          sign: tr.querySelector('[data-p="sign"]').checked
        };
        try {
          await updateUserPermissions(btn.dataset.savePerm, permissions);
          el("adminMsg").textContent = "પરવાનગીઓ સાચવાઈ.";
          el("adminMsg").className = "ok";
        } catch (err) {
          el("adminMsg").textContent = err.message;
          el("adminMsg").className = "error";
        }
      });
    });

    wrap.querySelectorAll("[data-pwd]").forEach((btn) => {
      btn.addEventListener("click", async () => {
        const pwd = prompt(btn.dataset.email + " — નવો પાસવર્ડ (ઓછામાં ઓછા ૬ અક્ષર):");
        if (pwd === null) return;
        try {
          await changeStaffPassword(btn.dataset.pwd, pwd);
          el("adminMsg").textContent = "પાસવર્ડ અપડેટ થયો.";
          el("adminMsg").className = "ok";
        } catch (err) {
          el("adminMsg").textContent = err.message;
          el("adminMsg").className = "error";
        }
      });
    });
  }

  // ——— Events ———
  function bindEvents() {
    el("btnRefreshCaptcha").addEventListener("click", generateCaptcha);

    el("loginForm").addEventListener("submit", async (e) => {
      e.preventDefault();
      el("loginError").textContent = "";
      const captcha = el("loginCaptcha").value.trim().toUpperCase();
      if (captcha !== currentCaptcha) {
        el("loginError").textContent = "કૅપ્ચા ખોટો છે.";
        generateCaptcha();
        return;
      }
      try {
        await login(el("loginEmail").value, el("loginPassword").value);
        await enterApp();
      } catch (err) {
        el("loginError").textContent = err.message;
        generateCaptcha();
      }
    });

    el("setupForm").addEventListener("submit", async (e) => {
      e.preventDefault();
      el("setupError").textContent = "";
      const pw = el("setupPassword").value;
      const pw2 = el("setupPassword2").value;
      if (pw.length < 6) {
        el("setupError").textContent = "પાસવર્ડ ઓછામાં ઓછા ૬ અક્ષરનો હોવો જોઈએ.";
        return;
      }
      if (pw !== pw2) {
        el("setupError").textContent = "પાસવર્ડ મેળ ખાતો નથી.";
        return;
      }
      try {
        await registerAdmin(el("setupEmail").value, pw);
        await enterApp();
      } catch (err) {
        el("setupError").textContent = err.message;
      }
    });

    el("btnLogout").addEventListener("click", () => logout());

    el("btnAdmin").addEventListener("click", () => openTab("admin"));

    document.querySelectorAll(".tab").forEach((t) => {
      t.addEventListener("click", () => openTab(t.dataset.tab));
    });

    el("entryForm").addEventListener("submit", async (e) => {
      e.preventDefault();
      el("formError").textContent = "";
      const name = el("fName").value.trim();
      const amount = el("fAmount").value;
      if (!name) { el("formError").textContent = "કૃપા કરીને નામ ભરો."; return; }
      if (!amount || Number(amount) <= 0) { el("formError").textContent = "કૃપા કરીને સાચી રકમ ભરો."; return; }

      const payload = {
        name,
        village: el("fVillage").value.trim(),
        amount,
        payMode: el("fPayMode").value,
        cheque: el("fCheque").value.trim()
      };

      try {
        let receipt;
        if (editingReceiptId) {
          receipt = await updateReceipt(editingReceiptId, payload);
          // keep original no/date
          const full = await getReceipt(editingReceiptId);
          receipt = full;
        } else {
          if (!canCreate()) throw new Error("બનાવવાની પરવાનગી નથી.");
          receipt = await createReceipt(payload);
        }
        editingReceiptId = null;
        el("entryForm").reset();
        const settings = await getSettings();
        fillReceiptView(receipt, settings);
        show("viewReceipt");
      } catch (err) {
        el("formError").textContent = err.message;
      }
    });

    el("btnBackApp").addEventListener("click", async () => {
      show("viewApp");
      await openTab("list");
    });

    el("btnPrint").addEventListener("click", () => window.print());

    // Signature pad
    el("btnClearPad").addEventListener("click", () => {
      clearSigPad();
      el("signMsg").textContent = "";
    });

    el("btnSavePad").addEventListener("click", async () => {
      el("signMsg").textContent = "";
      if (!canSign()) {
        el("signMsg").textContent = "સહીની પરવાનગી નથી.";
        return;
      }
      if (isSigPadEmpty()) {
        el("signMsg").textContent = "પહેલા પૅડ પર સહી કરો.";
        return;
      }
      const dataUrl = el("sigPad").toDataURL("image/png");
      await saveSettings({ signatureDataUrl: dataUrl });
      clearSigPad();
      await renderSignPanel();
      el("signMsg").textContent = "સહી સાચવાઈ — તમે બનાવેલી પહોંચ પર આવશે.";
      el("signMsg").className = "ok";
    });

    el("btnRemoveSig").addEventListener("click", async () => {
      if (!canSign()) return;
      await saveSettings({ signatureDataUrl: "" });
      clearSigPad();
      await renderSignPanel();
      el("signMsg").textContent = "સાચવેલી સહી કાઢી નાખી.";
      el("signMsg").className = "ok";
    });

    el("btnSaveQr").addEventListener("click", async () => {
      const text = el("adminQrText").value.trim();
      await saveSettings({ qrText: text });
      renderAdminQrPreview(text);
      el("adminMsg").textContent = "QR સાચવાયો. પહોંચ પર દેખાશે.";
      el("adminMsg").className = "ok";
    });

    el("btnGenCaptchaAdmin").addEventListener("click", () => {
      const code = generateCaptcha();
      el("adminCaptchaPreview").textContent = code;
      el("adminMsg").textContent = "નવો કૅપ્ચા: " + code + " (લૉગિન પર અલગ બને છે)";
      el("adminMsg").className = "ok";
    });

    el("addUserForm").addEventListener("submit", async (e) => {
      e.preventDefault();
      el("adminMsg").textContent = "";
      try {
        await addસ્ટાફUser({
          email: el("newUserEmail").value,
          password: el("newUserPassword").value,
          create: el("permCreate").checked,
          edit: el("permEdit").checked,
          delete: el("permDelete").checked,
          sign: el("permSign").checked
        });
        el("addUserForm").reset();
        el("permCreate").checked = true;
        el("permSign").checked = false;
        el("adminMsg").textContent = "યુઝર ઉમેરાયો. હવે તે લૉગિન કરી શકે છે.";
        el("adminMsg").className = "ok";
        await renderUsersTable();
      } catch (err) {
        el("adminMsg").textContent = err.message;
        el("adminMsg").className = "error";
      }
    });
  }

  // ——— Init ———
  async function initFirebase() {
    if (isDemo) return;
    firebase.initializeApp(window.FIREBASE_CONFIG);
    auth = firebase.auth();
    db = firebase.firestore();
  }

  async function boot() {
    el("demoBanner").classList.toggle("hidden", !isDemo);
    bindEvents();
    try {
      await initFirebase();
    } catch (err) {
      console.error(err);
      alert("Firebase init fail: " + err.message);
      return;
    }

    const ok = await restoreSession();
    if (ok) {
      await enterApp();
      return;
    }

    const adminExists = await hasAnyAdmin();
    if (!adminExists) {
      await showSetup();
    } else {
      showLogin();
    }
  }

  document.addEventListener("DOMContentLoaded", boot);
})();
