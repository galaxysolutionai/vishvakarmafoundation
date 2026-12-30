import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_user.dart';
import '../models/bill.dart';
import '../models/receipt.dart';
import '../utils/amount_words.dart';

class OrgSettings {
  const OrgSettings({
    this.signaturesByEmail = const {},
    this.signatureUpdatedAtMs = const {},
    this.signatureNoByEmail = const {},
    this.qrText =
        'Bank: Axis Bank Morbi | A/c 925020035881131 | IFSC UTIB0000662',
  });

  final Map<String, String> signaturesByEmail;
  /// email → updatedAt millis (for picking latest admin signature)
  final Map<String, int> signatureUpdatedAtMs;
  /// email → permanent signature number (1, 2, 3…)
  final Map<String, int> signatureNoByEmail;
  final String qrText;

  OrgSettings copyWith({
    Map<String, String>? signaturesByEmail,
    Map<String, int>? signatureUpdatedAtMs,
    Map<String, int>? signatureNoByEmail,
    String? qrText,
  }) {
    return OrgSettings(
      signaturesByEmail: signaturesByEmail ?? this.signaturesByEmail,
      signatureUpdatedAtMs:
          signatureUpdatedAtMs ?? this.signatureUpdatedAtMs,
      signatureNoByEmail: signatureNoByEmail ?? this.signatureNoByEmail,
      qrText: qrText ?? this.qrText,
    );
  }
}

class SignaturePick {
  const SignaturePick({
    required this.email,
    required this.sigNo,
    required this.base64,
  });

  final String email;
  final int sigNo;
  final String base64;
}

class AppStore extends ChangeNotifier {
  static const _adminExistsKey = 'vf_admin_exists';

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  final Map<String, AppUser> _users = {};
  final List<Receipt> _receipts = [];
  final List<Bill> _bills = [];
  /// Just-created bills until Firestore snapshot catches up (or read rules lag).
  final Map<String, Bill> _billCacheById = {};
  OrgSettings _settings = const OrgSettings();
  int _nextReceiptNo = 1;
  int _nextBillNo = 1;
  /// Deleted bill numbers waiting to be reused (org-wide; staff cannot scan all bills).
  final List<int> _freedBillNos = [];
  bool _billsSnapshotReady = false;
  bool _receiptsSnapshotReady = false;
  AppUser? _currentUser;
  bool _ready = false;
  bool _hasAdmin = false;
  bool _ignoreAuthBind = false;
  bool _sigNoMigrateBusy = false;
  String? _initError;
  /// In-memory Sig # → base64 so slip/PDF never re-hit Firebase per receipt.
  final Map<int, String> _signatureCacheByNo = {};
  final Map<String, String> _signatureCacheByEmail = {};

  StreamSubscription<User?>? _authSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _receiptsSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _billsSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _usersSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _signaturesSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _counterSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _billCounterSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _settingsSub;

  bool get ready => _ready;
  bool get receiptsReady => _receiptsSnapshotReady;
  bool get billsReady => _billsSnapshotReady;
  String? get initError => _initError;
  AppUser? get currentUser => _currentUser;
  bool get isLoggedIn => _currentUser != null;
  bool get hasAdmin => _hasAdmin;
  OrgSettings get settings => _settings;
  int get nextReceiptNo => _nextReceiptNo;
  int get nextBillNo => _nextBillNo;

  List<Receipt> get receipts {
    final me = _currentUser;
    Iterable<Receipt> source = _receipts;
    // Staff only see receipts they created; admin sees all.
    if (me != null && !me.isAdmin) {
      source = source.where((r) => r.createdBy == me.id);
    }
    final list = [...source];
    list.sort((a, b) => b.receiptNoNum.compareTo(a.receiptNoNum));
    return list;
  }

  /// Admin: all bills. Staff: only bills where [Bill.createdBy] is their uid.
  List<Bill> get bills {
    final me = _currentUser;
    Iterable<Bill> source = _bills;
    if (me != null && !me.isAdmin) {
      source = source.where((b) => b.createdBy == me.id);
    }
    final list = [...source];
    list.sort((a, b) => b.billNoNum.compareTo(a.billNoNum));
    return list;
  }

  bool canViewBill(Bill b) => _canAccessBill(b);

  /// Admin or creator of the bill.
  bool canModifyBill(Bill b) {
    final me = _currentUser;
    if (me == null) return false;
    if (me.isAdmin) return true;
    return b.createdBy == me.id;
  }

  /// Paid bills are view-only for staff (no edit/delete).
  bool canEditBill(Bill b) {
    if (!canEdit || !canModifyBill(b)) return false;
    final me = _currentUser;
    if (me != null && !me.isAdmin && b.isPaid) return false;
    return true;
  }

  bool canDeleteBill(Bill b) {
    if (!canDelete || !canModifyBill(b)) return false;
    final me = _currentUser;
    if (me != null && !me.isAdmin && b.isPaid) return false;
    return true;
  }

  void _assertStaffCanChangeBillContent(Bill b) {
    final me = _currentUser;
    if (me != null && !me.isAdmin && b.isPaid) {
      throw Exception('Paid bills cannot be edited or deleted.');
    }
  }

  bool _canAccessBill(Bill b) {
    final me = _currentUser;
    if (me == null) return false;
    if (me.isAdmin) return true;
    return b.createdBy == me.id;
  }

  bool _canAccessReceipt(Receipt r) {
    final me = _currentUser;
    if (me == null) return false;
    if (me.isAdmin) return true;
    return r.createdBy == me.id;
  }

  List<AppUser> get users {
    final list = _users.values.toList()
      ..sort((a, b) => a.email.compareTo(b.email));
    return list;
  }

  List<AppUser> get pendingUsers =>
      users.where((u) => u.isPending && !u.disabled).toList();

  List<AppUser> get approvedUsers {
    final meId = _currentUser?.id;
    final list =
        users.where((u) => u.isApproved && !u.disabled).toList();
    list.sort((a, b) {
      // Logged-in admin always on top.
      if (meId != null) {
        if (a.id == meId) return -1;
        if (b.id == meId) return 1;
      }
      // Rest: alphabetical by display name.
      return a.labelName.toLowerCase().compareTo(b.labelName.toLowerCase());
    });
    return list;
  }

  bool get canCreate =>
      _currentUser?.isAdmin == true || _currentUser?.permissions.create == true;
  bool get canEdit =>
      _currentUser?.isAdmin == true || _currentUser?.permissions.edit == true;
  bool get canDelete =>
      _currentUser?.isAdmin == true || _currentUser?.permissions.delete == true;
  bool get canSign =>
      _currentUser?.isAdmin == true || _currentUser?.permissions.sign == true;

  /// Missing numbers between 0001 and the next auto number (e.g. after deletes).
  List<int> get reusableReceiptNos {
    final used = _receipts.map((r) => r.receiptNoNum).toSet();
    final gaps = <int>[];
    for (var i = 1; i < _nextReceiptNo; i++) {
      if (!used.contains(i)) gaps.add(i);
    }
    return gaps;
  }

  /// Next number that will be assigned: smallest deleted gap first, else counter.
  int get upcomingReceiptNo {
    final gaps = reusableReceiptNos;
    if (gaps.isNotEmpty) return gaps.first;
    return _nextReceiptNo;
  }

  /// Missing bill numbers: counter `freed` list, plus admin-visible gaps after old deletes.
  List<int> get reusableBillNos {
    final freed = <int>{..._freedBillNos};
    final me = _currentUser;
    // Staff only load their own bills, so local gap scan is admin-only.
    // Wait for the first snapshot so an empty in-memory list is not treated as gaps.
    if (me != null && me.isAdmin && _billsSnapshotReady) {
      final used = _bills.map((b) => b.billNoNum).toSet();
      for (var i = 1; i < _nextBillNo; i++) {
        if (!used.contains(i)) freed.add(i);
      }
    }
    final gaps = freed.where((e) => e >= 1 && e < _nextBillNo).toList()..sort();
    return gaps;
  }

  /// Next bill number: smallest deleted gap first, else counter (same as receipts).
  int get upcomingBillNo {
    final gaps = reusableBillNos;
    if (gaps.isNotEmpty) return gaps.first;
    return _nextBillNo;
  }

  List<int> _parseFreedNos(dynamic raw) {
    return (raw as List?)
            ?.map((e) => (e as num).toInt())
            .where((e) => e >= 1)
            .toList() ??
        <int>[];
  }

  void _cacheSignature({int? sigNo, String? email, required String base64}) {
    if (base64.isEmpty) return;
    if (sigNo != null && sigNo > 0) {
      _signatureCacheByNo[sigNo] = base64;
    }
    final key = email?.trim().toLowerCase();
    if (key != null && key.isNotEmpty) {
      _signatureCacheByEmail[key] = base64;
    }
  }

  String? signatureForEmail(String? email) {
    if (email == null || email.trim().isEmpty) return null;
    final key = email.trim().toLowerCase();
    final cached = _signatureCacheByEmail[key];
    if (cached != null && cached.isNotEmpty) return cached;
    final sig = _settings.signaturesByEmail[key];
    if (sig == null || sig.isEmpty) return null;
    _cacheSignature(email: key, base64: sig);
    return sig;
  }

  int? signatureNoForEmail(String? email) {
    if (email == null || email.trim().isEmpty) return null;
    final n = _settings.signatureNoByEmail[email.trim().toLowerCase()];
    if (n == null || n <= 0) return null;
    return n;
  }

  int? get mySignatureNo => signatureNoForEmail(_currentUser?.email);

  String? get mySignature => signatureForEmail(_currentUser?.email);

  String? signatureByNo(int sigNo) {
    if (sigNo <= 0) return null;
    final cached = _signatureCacheByNo[sigNo];
    if (cached != null && cached.isNotEmpty) return cached;
    for (final e in _settings.signatureNoByEmail.entries) {
      if (e.value == sigNo) {
        final sig = signatureForEmail(e.key);
        if (sig != null && sig.isNotEmpty) {
          _cacheSignature(sigNo: sigNo, email: e.key, base64: sig);
          return sig;
        }
      }
    }
    return null;
  }

  String? emailForSignatureNo(int sigNo) {
    if (sigNo <= 0) return null;
    for (final e in _settings.signatureNoByEmail.entries) {
      if (e.value == sigNo) return e.key;
    }
    return null;
  }

  /// Admin signature for staff fallback.
  /// If multiple admins signed, uses the **most recently updated** one.
  String? get adminSignature => adminSignaturePick?.base64;

  SignaturePick? get adminSignaturePick {
    String? bestEmail;
    var bestMs = -1;
    for (final u in approvedUsers.where((u) => u.isAdmin && !u.disabled)) {
      final email = u.email.trim().toLowerCase();
      final sig = signatureForEmail(email);
      if (sig == null || sig.isEmpty) continue;
      final ms = _settings.signatureUpdatedAtMs[email] ?? 0;
      if (ms >= bestMs) {
        bestMs = ms;
        bestEmail = email;
      }
    }
    if (bestEmail == null) return null;
    final b64 = signatureForEmail(bestEmail);
    if (b64 == null || b64.isEmpty) return null;
    final no = signatureNoForEmail(bestEmail) ?? 0;
    return SignaturePick(email: bestEmail, sigNo: no, base64: b64);
  }

  /// Resolve signature that will be stamped on a new receipt.
  SignaturePick? resolveSignatureForSave() {
    final me = _currentUser;
    if (me == null) return null;
    final mine = mySignature;
    if (mine != null && mine.isNotEmpty) {
      return SignaturePick(
        email: me.email.trim().toLowerCase(),
        sigNo: mySignatureNo ?? 0,
        base64: mine,
      );
    }
    return adminSignaturePick;
  }

  /// Ensures the chosen signature has a permanent Sig # before receipt save.
  Future<SignaturePick?> _ensureSignaturePickWithNo() async {
    var pick = resolveSignatureForSave();
    if (pick == null) return null;
    if (pick.sigNo > 0) return pick;

    final sigRef = _db.collection('signatures').doc(pick.email);
    final counterRef = _db.collection('counters').doc('signatures');
    final assigned = await _db.runTransaction<int>((tx) async {
      final existing = await tx.get(sigRef);
      final prev = (existing.data()?['sigNo'] as num?)?.toInt() ?? 0;
      if (prev > 0) return prev;
      final cSnap = await tx.get(counterRef);
      final next = (cSnap.data()?['next'] as int?) ?? 1;
      tx.set(counterRef, {'next': next + 1}, SetOptions(merge: true));
      tx.set(sigRef, {'sigNo': next}, SetOptions(merge: true));
      return next;
    });

    return SignaturePick(
      email: pick.email,
      sigNo: assigned,
      base64: pick.base64,
    );
  }

  /// Slip signature for a saved receipt: receipt snapshot → Sig # cache → creator/admin.
  String? signatureForReceipt(
    String? createdByEmail, {
    int signatureNo = 0,
    String? signatureEmail,
    String? signatureBase64,
  }) {
    final embedded = signatureBase64?.trim() ?? '';
    if (embedded.isNotEmpty) {
      _cacheSignature(
        sigNo: signatureNo,
        email: signatureEmail,
        base64: embedded,
      );
      return embedded;
    }
    if (signatureNo > 0) {
      final byNo = signatureByNo(signatureNo);
      if (byNo != null && byNo.isNotEmpty) return byNo;
    }
    final lockedEmail = signatureForEmail(signatureEmail);
    if (lockedEmail != null && lockedEmail.isNotEmpty) {
      _cacheSignature(
        sigNo: signatureNo,
        email: signatureEmail,
        base64: lockedEmail,
      );
      return lockedEmail;
    }
    final own = signatureForEmail(createdByEmail);
    if (own != null && own.isNotEmpty) return own;
    return adminSignature;
  }

  String? signatureForSavedReceipt(Receipt receipt) {
    return signatureForReceipt(
      receipt.createdByEmail,
      signatureNo: receipt.signatureNo,
      signatureEmail: receipt.signatureEmail,
      signatureBase64: receipt.signatureBase64,
    );
  }

  /// Before save: admin must have signed; staff may use admin signature.
  void ensureSignatureReadyForSave() {
    final me = _currentUser;
    if (me == null) throw Exception('Login required.');

    final mine = mySignature;
    if (mine != null && mine.isNotEmpty) return;

    if (me.isAdmin) {
      throw Exception(
        'Please save your signature first from the Sign tab. Receipts need an admin signature.',
      );
    }

    if (adminSignature != null) return;

    throw Exception(
      'No signature found. Ask admin to save a signature, or save your own from the Sign tab (if allowed).',
    );
  }

  Future<void> init() async {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }

      // Local cache: ek baar admin ban gaya to Setup dubara mat dikhao
      final prefs = await SharedPreferences.getInstance();
      _hasAdmin = prefs.getBool(_adminExistsKey) ?? false;

      await _refreshHasAdmin();

      _authSub = _auth.authStateChanges().listen((user) async {
        if (_ignoreAuthBind) return;
        if (user == null) {
          await _clearSessionListeners();
          _currentUser = null;
          _receipts.clear();
          _bills.clear();
          _billCacheById.clear();
          _freedBillNos.clear();
          _billsSnapshotReady = false;
          _receiptsSnapshotReady = false;
          _users.clear();
          notifyListeners();
          return;
        }
        // init() / login() may already have loaded this user.
        if (_currentUser?.id == user.uid) return;
        try {
          await _bindUser(user.uid);
        } catch (e) {
          debugPrint('[auth] session bind failed: $e');
        }
      });

      final existing = _auth.currentUser;
      debugPrint('[auth] startup: saved session ${existing != null}');
      if (existing != null) {
        await _bindUser(existing.uid);
      }
    } catch (e) {
      _initError = e.toString();
    } finally {
      _ready = true;
      notifyListeners();
    }
  }

  Future<void> _markAdminExists() async {
    _hasAdmin = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_adminExistsKey, true);
  }

  Future<void> _clearAdminExists() async {
    _hasAdmin = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_adminExistsKey, false);
  }

  Future<void> _refreshHasAdmin() async {
    try {
      // Source of truth = approved admin in Firestore (not local / meta cache).
      // Local flag alone caused "approval pending" after Firebase data wipe.
      final snap = await _db
          .collection('users')
          .where('role', isEqualTo: 'admin')
          .limit(20)
          .get();
      final hasApprovedAdmin = snap.docs.any((d) {
        final data = d.data();
        final status = (data['status'] as String?) ?? 'approved';
        final disabled = data['disabled'] as bool? ?? false;
        return status == 'approved' && !disabled;
      });

      if (hasApprovedAdmin) {
        await _markAdminExists();
        await _db.collection('meta').doc('config').set(
          {'adminExists': true},
          SetOptions(merge: true),
        );
        return;
      }

      await _clearAdminExists();
      await _db.collection('meta').doc('config').set(
        {'adminExists': false},
        SetOptions(merge: true),
      );
    } catch (_) {
      // Network / rules fail — keep previous local cache
    }
  }

  Future<void> _clearSessionListeners() async {
    await _receiptsSub?.cancel();
    await _billsSub?.cancel();
    await _usersSub?.cancel();
    await _signaturesSub?.cancel();
    await _counterSub?.cancel();
    await _billCounterSub?.cancel();
    await _settingsSub?.cancel();
    _receiptsSub = null;
    _billsSub = null;
    _usersSub = null;
    _signaturesSub = null;
    _counterSub = null;
    _billCounterSub = null;
    _settingsSub = null;
    _signatureCacheByNo.clear();
    _signatureCacheByEmail.clear();
  }

  AppUser _userFromDoc(String uid, Map<String, dynamic> data) {
    return AppUser(
      id: uid,
      email: (data['email'] as String?) ?? '',
      passwordHash: '',
      role: (data['role'] as String?) ?? 'staff',
      permissions: UserPermissions.fromJson(
        (data['permissions'] as Map?)?.cast<String, dynamic>(),
      ),
      displayName: (data['displayName'] as String?) ?? '',
      disabled: data['disabled'] as bool? ?? false,
      status: (data['status'] as String?) ?? 'approved',
    );
  }

  Future<void>? _bindInFlight;
  String? _bindInFlightUid;

  /// Startup/login and the auth listener can ask for the same user together;
  /// they share one load so a late duplicate cannot undo the first.
  Future<void> _bindUser(String uid) {
    final running = _bindInFlight;
    if (running != null && _bindInFlightUid == uid) return running;
    late final Future<void> task;
    task = _loadUser(uid).whenComplete(() {
      if (identical(_bindInFlight, task)) {
        _bindInFlight = null;
        _bindInFlightUid = null;
      }
    });
    _bindInFlight = task;
    _bindInFlightUid = uid;
    return task;
  }

  Future<void> _loadUser(String uid) async {
    final doc = await _db.collection('users').doc(uid).get();
    // Signed out (or switched account) while loading.
    if (_auth.currentUser?.uid != uid) return;
    if (!doc.exists) {
      if (doc.metadata.isFromCache) {
        // Offline: the cache cannot prove the account is gone, keep the session.
        throw Exception('No internet. Please check your connection.');
      }
      debugPrint('[auth] sign-out: user document missing');
      await _auth.signOut();
      _currentUser = null;
      notifyListeners();
      return;
    }
    final data = doc.data()!;
    var user = _userFromDoc(uid, data);
    if (user.disabled || !user.isApproved) {
      debugPrint(
        '[auth] user not active: status=${user.status} disabled=${user.disabled}',
      );
    }
    if (user.disabled && !user.isPending) {
      await _auth.signOut();
      throw Exception('Account is disabled.');
    }
    // After a Firebase wipe, a "pending" first admin can get stuck with nobody
    // to approve them — promote if no approved admin exists yet.
    if (user.isPending && user.isAdmin) {
      await _refreshHasAdmin();
      if (!_hasAdmin) {
        await _db.collection('users').doc(uid).set({
          'role': 'admin',
          'status': 'approved',
          'permissions': UserPermissions.full.toJson(),
          'disabled': false,
          'approvedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        await _db.collection('meta').doc('config').set({'adminExists': true});
        await _markAdminExists();
        user = user.copyWith(
          status: 'approved',
          role: 'admin',
          permissions: UserPermissions.full,
          disabled: false,
        );
      }
    }
    if (user.isPending) {
      await _auth.signOut();
      throw Exception(
        'Admin approve pending — you can log in after admin approval.',
      );
    }
    if (user.isRejected) {
      await _auth.signOut();
      throw Exception('Admin rejected this registration.');
    }
    if (user.disabled) {
      await _auth.signOut();
      throw Exception('Account is disabled.');
    }
    _currentUser = user;
    _initError = null;
    if (user.isAdmin) await _markAdminExists();
    await _clearSessionListeners();
    _listenData();
    notifyListeners();
  }

  void _listenData() {
    _receiptsSnapshotReady = false;
    _billsSnapshotReady = false;
    _receiptsSub = _db
        .collection('receipts')
        .orderBy('receiptNoNum', descending: true)
        .snapshots()
        .listen((snap) {
      final list = snap.docs.map((d) {
        final m = d.data();
        return Receipt.fromJson({...m, 'id': d.id});
      }).toList();
      // Warm Sig # cache from receipt snapshots (no extra Firebase reads).
      for (final r in list) {
        if (r.signatureBase64.trim().isEmpty) continue;
        _cacheSignature(
          sigNo: r.signatureNo,
          email: r.signatureEmail,
          base64: r.signatureBase64,
        );
      }
      _receipts
        ..clear()
        ..addAll(list);
      _receiptsSnapshotReady = true;
      notifyListeners();
    });

    final me = _currentUser;
    Query<Map<String, dynamic>> billsQuery = _db.collection('bills');
    if (me != null && !me.isAdmin) {
      billsQuery = billsQuery.where('createdBy', isEqualTo: me.id);
    }
    _billsSub = billsQuery
        .orderBy('billNoNum', descending: true)
        .snapshots()
        .listen((snap) {
      final list = snap.docs
          .map((d) => Bill.fromJson({...d.data(), 'id': d.id}))
          .toList();
      for (final b in list) {
        _billCacheById[b.id] = b;
      }
      _bills
        ..clear()
        ..addAll(list);
      _billsSnapshotReady = true;
      notifyListeners();
    });

    _usersSub = _db.collection('users').snapshots().listen((snap) {
      _users
        ..clear()
        ..addEntries(snap.docs.map((d) {
          return MapEntry(d.id, _userFromDoc(d.id, d.data()));
        }));
      final me = _currentUser;
      if (me != null && _users.containsKey(me.id)) {
        final updated = _users[me.id]!;
        if (!updated.isApproved || updated.disabled) {
          debugPrint(
            '[auth] sign-out: status=${updated.status} disabled=${updated.disabled}',
          );
          _auth.signOut();
          return;
        }
        _currentUser = updated;
      }
      notifyListeners();
    });

    _signaturesSub =
        _db.collection('signatures').snapshots().listen((snap) {
      final map = <String, String>{};
      final times = <String, int>{};
      final nos = <String, int>{};
      for (final d in snap.docs) {
        final data = d.data();
        final sig = data['signatureBase64'] as String? ?? '';
        if (sig.isEmpty) continue;
        final key = d.id.toLowerCase();
        map[key] = sig;
        final ts = data['updatedAt'];
        if (ts is Timestamp) {
          times[key] = ts.millisecondsSinceEpoch;
        } else {
          times[key] = 0;
        }
        final n = (data['sigNo'] as num?)?.toInt() ?? 0;
        if (n > 0) nos[key] = n;
        _cacheSignature(sigNo: n, email: key, base64: sig);
      }
      _settings = _settings.copyWith(
        signaturesByEmail: map,
        signatureUpdatedAtMs: times,
        signatureNoByEmail: nos,
      );
      notifyListeners();
      _migrateMissingSignatureNumbers(snap);
    });

    _counterSub =
        _db.collection('counters').doc('receipts').snapshots().listen((doc) {
      _nextReceiptNo = (doc.data()?['next'] as int?) ?? 1;
      notifyListeners();
    });

    _billCounterSub =
        _db.collection('counters').doc('bills').snapshots().listen((doc) {
      final data = doc.data();
      _nextBillNo = (data?['next'] as int?) ?? 1;
      _freedBillNos
        ..clear()
        ..addAll(_parseFreedNos(data?['freed']));
      notifyListeners();
    });

    _settingsSub =
        _db.collection('settings').doc('org').snapshots().listen((doc) {
      final qr = doc.data()?['qrText'] as String?;
      if (qr != null) {
        _settings = _settings.copyWith(qrText: qr);
        notifyListeners();
      }
    });
  }

  /// Returns a Gujarati success message. First admin is auto-approved & logged in.
  Future<String> registerUser({
    required String email,
    required String password,
    required String role,
    required String displayName,
  }) async {
    await _refreshHasAdmin();
    final name = displayName.trim();
    if (name.isEmpty) {
      throw Exception('Please enter your name.');
    }
    if (email.trim().isEmpty) {
      throw Exception('Please enter your email.');
    }
    if (password.length < 6) {
      throw Exception('Password must be at least 6 characters.');
    }
    final normalized = email.trim().toLowerCase();
    final wantAdmin = role == 'admin';
    final firstAdmin = wantAdmin && !_hasAdmin;

    // Staff cannot register before the first admin exists.
    if (!wantAdmin && !_hasAdmin) {
      throw Exception(
        'No admin account yet. Please register as Admin first, then staff can register.',
      );
    }

    _ignoreAuthBind = true;
    try {
      late final UserCredential cred;
      try {
        cred = await _auth.createUserWithEmailAndPassword(
          email: normalized,
          password: password,
        );
      } on FirebaseAuthException catch (e) {
        throw Exception(_authErrorGu(e));
      }
      final uid = cred.user!.uid;

      if (firstAdmin) {
        await _db.collection('users').doc(uid).set({
          'email': normalized,
          'displayName': name,
          'role': 'admin',
          'status': 'approved',
          'permissions': UserPermissions.full.toJson(),
          'disabled': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
        await _db.collection('counters').doc('receipts').set({'next': 1});
        await _db
            .collection('counters')
            .doc('bills')
            .set({'next': 1, 'freed': <int>[]});
        await _db.collection('settings').doc('org').set({
          'qrText': _settings.qrText,
        }, SetOptions(merge: true));
        await _db.collection('meta').doc('config').set({'adminExists': true});
        await _markAdminExists();
        _ignoreAuthBind = false;
        await _bindUser(uid);
        return 'First admin created. App is ready.';
      }

      await _db.collection('users').doc(uid).set({
        'email': normalized,
        'displayName': name,
        'role': wantAdmin ? 'admin' : 'staff',
        'status': 'pending',
        'permissions': wantAdmin
            ? UserPermissions.full.toJson()
            : UserPermissions.staffDefault.toJson(),
        'disabled': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
      await _auth.signOut();
      _currentUser = null;
      notifyListeners();
      return wantAdmin
          ? 'Registered. Admin approve pending — login after approval.'
          : 'Registered. Admin approve pending — login after approval.';
    } finally {
      _ignoreAuthBind = false;
    }
  }

  @Deprecated('Use registerUser')
  Future<void> registerAdmin(String email, String password) async {
    await registerUser(
      email: email,
      password: password,
      role: 'admin',
      displayName: 'Admin',
    );
  }

  Future<void> login(
    String email,
    String password, {
    required String expectedRole,
  }) async {
    final normalized = email.trim().toLowerCase();
    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: normalized,
        password: password,
      );
      await _bindUser(cred.user!.uid);
      final user = _currentUser;
      if (user == null) {
        throw Exception('Login failed.');
      }
      if (expectedRole == 'admin' && !user.isAdmin) {
        await logout();
        throw Exception('This is a staff account. Choose Staff login.');
      }
      if (expectedRole == 'staff' && user.isAdmin) {
        await logout();
        throw Exception('This is an admin account. Choose Admin login.');
      }
      if (user.isAdmin) await _markAdminExists();
    } on FirebaseAuthException catch (e) {
      throw Exception(_authErrorGu(e));
    }
  }

  Future<void> approveUser(String userId, {String? role}) async {
    if (_currentUser?.isAdmin != true) {
      throw Exception('Only admin can approve.');
    }
    final user = _users[userId];
    if (user == null) throw Exception('User not found.');
    final nextRole = role ?? user.role;
    final perms = nextRole == 'admin'
        ? UserPermissions.full
        : user.permissions;
    await _db.collection('users').doc(userId).update({
      'status': 'approved',
      'role': nextRole,
      'permissions': perms.toJson(),
      'disabled': false,
      'approvedAt': FieldValue.serverTimestamp(),
      'approvedBy': _currentUser!.id,
    });
    if (nextRole == 'admin') {
      await _db.collection('meta').doc('config').set(
        {'adminExists': true},
        SetOptions(merge: true),
      );
      await _markAdminExists();
    }
  }

  Future<void> rejectUser(String userId) async {
    if (_currentUser?.isAdmin != true) {
      throw Exception('Only admin can reject.');
    }
    if (userId == _currentUser!.id) {
      throw Exception('You cannot reject yourself.');
    }
    await _db.collection('users').doc(userId).update({
      'status': 'rejected',
      'disabled': true,
      'rejectedAt': FieldValue.serverTimestamp(),
      'rejectedBy': _currentUser!.id,
    });
  }

  /// Soft-deletes a staff account (blocks login). Cannot delete self or admins.
  Future<void> deleteUserAccount(String userId) async {
    if (_currentUser?.isAdmin != true) {
      throw Exception('Only admin can delete accounts.');
    }
    if (userId == _currentUser!.id) {
      throw Exception('You cannot delete your own account.');
    }
    final user = _users[userId];
    if (user == null) throw Exception('User not found.');
    if (user.isAdmin) {
      throw Exception(
        'Admin accounts cannot be deleted. Convert to Staff first.',
      );
    }

    await _db.collection('users').doc(userId).update({
      'status': 'deleted',
      'disabled': true,
      'deletedAt': FieldValue.serverTimestamp(),
      'deletedBy': _currentUser!.id,
    });

    final email = user.email.trim().toLowerCase();
    if (email.isNotEmpty) {
      try {
        await _db.collection('signatures').doc(email).delete();
      } catch (_) {}
    }
  }

  Future<void> setUserRole(String userId, String role) async {
    if (_currentUser?.isAdmin != true) {
      throw Exception('Only admin can change role.');
    }
    if (role != 'admin' && role != 'staff') {
      throw Exception('Invalid role.');
    }
    final user = _users[userId];
    if (user == null) throw Exception('User not found.');
    if (userId == _currentUser!.id && role != 'admin') {
      throw Exception('You cannot remove your own admin role.');
    }
    await _db.collection('users').doc(userId).update({
      'role': role,
      'permissions': role == 'admin'
          ? UserPermissions.full.toJson()
          : UserPermissions.staffDefault.toJson(),
      'roleChangedAt': FieldValue.serverTimestamp(),
      'roleChangedBy': _currentUser!.id,
    });
    if (role == 'admin') {
      await _markAdminExists();
    }
  }

  String _authErrorGu(FirebaseAuthException e) {
    switch (e.code) {
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
      case 'INVALID_LOGIN_CREDENTIALS':
        return 'Incorrect email or password.';
      case 'invalid-email':
        return 'Invalid email address.';
      case 'user-disabled':
        return 'Account is disabled.';
      case 'too-many-requests':
        return 'Too many attempts. Try again later.';
      case 'network-request-failed':
        return 'Network error. Check your internet.';
      case 'email-already-in-use':
        return 'This email is already in use.';
      case 'weak-password':
        return 'Password must be at least 6 characters.';
      default:
        return e.message?.isNotEmpty == true
            ? e.message!
            : 'Login failed. Please try again.';
    }
  }

  Future<void> logout() async {
    await _clearSessionListeners();
    _currentUser = null;
    _receipts.clear();
    _bills.clear();
    _billCacheById.clear();
    _freedBillNos.clear();
    _billsSnapshotReady = false;
    _receiptsSnapshotReady = false;
    // Admin pehle se hai â€” Logout ke baad Login dikhe, Setup nahi
    await _markAdminExists();
    await _auth.signOut();
    notifyListeners();
  }

  Future<AppUser> addStaff({
    required String email,
    required String password,
    required UserPermissions permissions,
    String displayName = '',
  }) async {
    if (_currentUser?.isAdmin != true) {
      throw Exception('Only admin can add users.');
    }
    final normalized = email.trim().toLowerCase();
    final name = displayName.trim().isNotEmpty
        ? displayName.trim()
        : normalized.split('@').first;
    if (password.length < 6) {
      throw Exception('Password must be at least 6 characters.');
    }

    final secondary = await Firebase.initializeApp(
      name: 'Secondary-${DateTime.now().millisecondsSinceEpoch}',
      options: Firebase.app().options,
    );
    try {
      final secondaryAuth = FirebaseAuth.instanceFor(app: secondary);
      late final UserCredential cred;
      try {
        cred = await secondaryAuth.createUserWithEmailAndPassword(
          email: normalized,
          password: password,
        );
      } on FirebaseAuthException catch (e) {
        throw Exception(_authErrorGu(e));
      }
      final uid = cred.user!.uid;
      await _db.collection('users').doc(uid).set({
        'email': normalized,
        'displayName': name,
        'role': 'staff',
        'status': 'approved',
        'permissions': permissions.toJson(),
        'disabled': false,
        'createdAt': FieldValue.serverTimestamp(),
        'createdBy': _currentUser!.id,
      });
      await secondaryAuth.signOut();
      return AppUser(
        id: uid,
        email: normalized,
        passwordHash: '',
        role: 'staff',
        permissions: permissions,
        displayName: name,
        status: 'approved',
      );
    } finally {
      await secondary.delete();
    }
  }

  Future<void> updatePermissions(
    String userId,
    UserPermissions permissions,
  ) async {
    if (_currentUser?.isAdmin != true) {
      throw Exception('Only admin can change permissions.');
    }
    final user = _users[userId];
    if (user == null) throw Exception('User not found.');
    if (user.isAdmin) throw Exception('Admin permissions cannot be changed.');
    if (!user.isApproved) {
      throw Exception('Approve the user first.');
    }
    await _db.collection('users').doc(userId).update({
      'permissions': permissions.toJson(),
    });
  }

  Future<void> promoteToAdmin(String userId) async {
    final user = _users[userId];
    if (user == null) throw Exception('User not found.');
    if (user.isPending) {
      await approveUser(userId, role: 'admin');
      return;
    }
    await setUserRole(userId, 'admin');
  }

  /// Firebase client cannot set another user's password directly.
  /// Sends a password-reset email. Admin can reset any user (including self).
  Future<void> sendPasswordResetEmailForUser(String userId) async {
    final me = _currentUser;
    if (me == null) throw Exception('Login required.');

    final user = _users[userId];
    if (user == null) throw Exception('User not found.');

    final isSelf = userId == me.id;
    if (!isSelf && !me.isAdmin) {
      throw Exception('Only admin can reset other users’ passwords.');
    }

    await _auth.sendPasswordResetEmail(email: user.email);
  }

  /// Logged-in user resets their own password via email link.
  Future<void> sendMyPasswordResetEmail() async {
    final email = _currentUser?.email;
    if (email == null || email.isEmpty) {
      throw Exception('Login required.');
    }
    await _auth.sendPasswordResetEmail(email: email);
  }

  Future<void> updateMyDisplayName(String name) async {
    final me = _currentUser;
    if (me == null) throw Exception('Login required.');
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw Exception('Please enter your name.');
    }
    await _db.collection('users').doc(me.id).update({
      'displayName': trimmed,
      'nameUpdatedAt': FieldValue.serverTimestamp(),
    });
    _currentUser = me.copyWith(displayName: trimmed);
    _users[me.id] = _currentUser!;
    notifyListeners();
  }

  @Deprecated('Use sendPasswordResetEmailForUser')
  Future<void> changeStaffPassword(String userId, String newPassword) async {
    await sendPasswordResetEmailForUser(userId);
  }

  Future<void> _migrateMissingSignatureNumbers(
    QuerySnapshot<Map<String, dynamic>> snap,
  ) async {
    if (_sigNoMigrateBusy) return;
    final missing = snap.docs.where((d) {
      final data = d.data();
      final sig = data['signatureBase64'] as String? ?? '';
      final n = (data['sigNo'] as num?)?.toInt() ?? 0;
      return sig.isNotEmpty && n <= 0;
    }).toList();
    if (missing.isEmpty) return;

    _sigNoMigrateBusy = true;
    try {
      missing.sort((a, b) {
        final at = a.data()['updatedAt'];
        final bt = b.data()['updatedAt'];
        final am = at is Timestamp ? at.millisecondsSinceEpoch : 0;
        final bm = bt is Timestamp ? bt.millisecondsSinceEpoch : 0;
        return am.compareTo(bm);
      });

      final counterRef = _db.collection('counters').doc('signatures');
      await _db.runTransaction((tx) async {
        final cSnap = await tx.get(counterRef);
        var next = (cSnap.data()?['next'] as int?) ?? 1;
        // Also respect max already assigned in this snap
        for (final d in snap.docs) {
          final n = (d.data()['sigNo'] as num?)?.toInt() ?? 0;
          if (n >= next) next = n + 1;
        }
        for (final d in missing) {
          tx.set(
            d.reference,
            {'sigNo': next},
            SetOptions(merge: true),
          );
          next += 1;
        }
        tx.set(counterRef, {'next': next}, SetOptions(merge: true));
      });
    } catch (_) {
      // Best-effort backfill for old signatures.
    } finally {
      _sigNoMigrateBusy = false;
    }
  }

  Future<void> saveMySignature(String signatureBase64) async {
    if (!canSign) {
      throw Exception('No signature permission. Ask admin.');
    }
    final email = _currentUser?.email;
    if (email == null) throw Exception('Login required.');
    final key = email.toLowerCase();
    final sigRef = _db.collection('signatures').doc(key);
    final counterRef = _db.collection('counters').doc('signatures');

    await _db.runTransaction((tx) async {
      final existing = await tx.get(sigRef);
      final prevNo = (existing.data()?['sigNo'] as num?)?.toInt() ?? 0;
      int sigNo = prevNo;
      if (sigNo <= 0) {
        final cSnap = await tx.get(counterRef);
        sigNo = (cSnap.data()?['next'] as int?) ?? 1;
        tx.set(counterRef, {'next': sigNo + 1}, SetOptions(merge: true));
      }
      tx.set(sigRef, {
        'signatureBase64': signatureBase64,
        'email': key,
        'sigNo': sigNo,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': _currentUser!.id,
      }, SetOptions(merge: true));
    });
  }

  Future<void> clearMySignature() async {
    if (!canSign) {
      throw Exception('No signature permission.');
    }
    final email = _currentUser?.email;
    if (email == null) throw Exception('Login required.');
    await _db.collection('signatures').doc(email.toLowerCase()).delete();
  }

  Future<void> saveQrText(String qrText) async {
    if (_currentUser?.isAdmin != true) {
      throw Exception('Only admin can change QR.');
    }
    await _db.collection('settings').doc('org').set({
      'qrText': qrText,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  void _ensureCashAmountAllowed(String payMode, double amount) {
    if (payMode == 'રોકડા' && amount > 9999) {
      throw Exception(
        'Cash receipt max amount is ₹9,999. Use Cheque / UPI for higher amount.',
      );
    }
  }

  Future<Receipt> createReceipt({
    required String name,
    required String village,
    required double amount,
    required String payMode,
    required String cheque,
    String whatsapp = '',
  }) async {
    if (!canCreate) throw Exception('No create permission.');
    _ensureCashAmountAllowed(payMode, amount);
    ensureSignatureReadyForSave();
    final user = _currentUser!;
    final sigPick = await _ensureSignaturePickWithNo();
    if (sigPick == null) {
      throw Exception(
        'Signature number not ready. Open Sign tab, save signature once, then try again.',
      );
    }
    final counterRef = _db.collection('counters').doc('receipts');
    // Includes deletes not yet stored in counter.freed
    final localGaps = reusableReceiptNos;

    final n = await _db.runTransaction<int>((tx) async {
      final snap = await tx.get(counterRef);
      final data = snap.data() ?? {};
      final current = (data['next'] as int?) ?? 1;
      final freed = <int>{
        ...(data['freed'] as List?)?.map((e) => (e as num).toInt()) ??
            const <int>[],
        ...localGaps,
      }.where((e) => e >= 1 && e < current).toList()
        ..sort();

      // Use smallest deleted/missing number first, then new series.
      if (freed.isNotEmpty) {
        final want = freed.removeAt(0);
        tx.set(counterRef, {'freed': freed}, SetOptions(merge: true));
        return want;
      }

      tx.set(
        counterRef,
        {'next': current + 1, 'freed': freed},
        SetOptions(merge: true),
      );
      return current;
    });

    final ref = _db.collection('receipts').doc();
    final receipt = Receipt(
      id: ref.id,
      receiptNo: padReceiptNo(n),
      receiptNoNum: n,
      date: todayFormatted(),
      name: name.trim(),
      village: village.trim(),
      amount: amount,
      amountWords: amountToWords(amount),
      payMode: payMode,
      cheque: cheque.trim(),
      whatsapp: whatsapp.trim(),
      createdBy: user.id,
      createdByEmail: user.email,
      createdByName: user.displayName.trim().isNotEmpty
          ? user.displayName.trim()
          : user.email,
      createdAt: DateTime.now().toIso8601String(),
      signatureNo: sigPick.sigNo,
      signatureEmail: sigPick.email,
      signatureBase64: sigPick.base64,
    );

    _cacheSignature(
      sigNo: sigPick.sigNo,
      email: sigPick.email,
      base64: sigPick.base64,
    );

    final payload = receipt.toJson()..remove('id');
    await ref.set({
      ...payload,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return receipt;
  }

  Future<Bill> createBill({required List<BillLineItem> items}) async {
    if (!canCreate) throw Exception('No create permission.');
    if (items.isEmpty) throw Exception('Add at least one item.');
    final user = _currentUser!;

    double total = 0;
    for (final it in items) {
      total += it.lineTotal;
    }
    if (total <= 0) {
      throw Exception('Bill total must be greater than zero.');
    }

    final counterRef = _db.collection('counters').doc('bills');
    final billRef = _db.collection('bills').doc();
    final date = todayFormatted();
    final creatorName = user.displayName.trim().isNotEmpty
        ? user.displayName.trim()
        : user.email;
    // Includes deletes not yet stored in counter.freed (admin gap scan).
    final localGaps = reusableBillNos;

    late final int n;
    try {
      n = await _db.runTransaction<int>((tx) async {
        final snap = await tx.get(counterRef);
        final data = snap.data() ?? {};
        final current = (data['next'] as int?) ?? 1;
        final freed = <int>{
          ..._parseFreedNos(data['freed']),
          ...localGaps,
        }.where((e) => e >= 1 && e < current).toList()
          ..sort();

        // Use smallest deleted/missing number first, then new series.
        final int assigned;
        if (freed.isNotEmpty) {
          assigned = freed.removeAt(0);
          tx.set(counterRef, {'freed': freed}, SetOptions(merge: true));
        } else {
          assigned = current;
          tx.set(
            counterRef,
            {'next': current + 1, 'freed': freed},
            SetOptions(merge: true),
          );
        }

        tx.set(billRef, {
          'billNo': padReceiptNo(assigned),
          'billNoNum': assigned,
          'date': date,
          'items': items.map((e) => e.toJson()).toList(),
          'total': total,
          'createdBy': user.id,
          'createdByEmail': user.email,
          'createdByName': creatorName,
          'createdAt': FieldValue.serverTimestamp(),
          'paymentStatus': 'unpaid',
        });
        return assigned;
      });
    } on FirebaseException catch (e) {
      throw Exception(
        e.code == 'permission-denied'
            ? 'Could not save bill — add bills rules in Firebase Console '
                '(see firestore.rules.example).'
            : (e.message?.isNotEmpty == true
                ? e.message!
                : 'Could not save bill.'),
      );
    }

    final bill = Bill(
      id: billRef.id,
      billNo: padReceiptNo(n),
      billNoNum: n,
      date: date,
      items: items,
      total: total,
      createdBy: user.id,
      createdByEmail: user.email,
      createdByName: creatorName,
      createdAt: DateTime.now().toIso8601String(),
      paymentStatus: 'unpaid',
    );

    _freedBillNos.remove(n);
    if (n >= _nextBillNo) {
      _nextBillNo = n + 1;
    }
    _billCacheById[bill.id] = bill;
    if (!_bills.any((b) => b.id == bill.id)) {
      _bills.add(bill);
      _bills.sort((a, b) => b.billNoNum.compareTo(a.billNoNum));
    }
    notifyListeners();
    return bill;
  }

  Bill? getBill(String id, {Bill? orElse}) {
    Bill? b;
    try {
      b = _bills.firstWhere((x) => x.id == id);
    } catch (_) {
      b = _billCacheById[id];
    }
    b ??= orElse;
    if (b == null) return null;
    if (!_canAccessBill(b)) return null;
    return b;
  }

  Future<Bill> updateBill({
    required String id,
    required List<BillLineItem> items,
  }) async {
    if (!canEdit) throw Exception('No edit permission.');
    if (items.isEmpty) throw Exception('Add at least one item.');
    final existing = getBill(id);
    if (existing == null) throw Exception('Bill not found.');
    if (!canModifyBill(existing)) {
      throw Exception('You can only edit your own bills.');
    }
    _assertStaffCanChangeBillContent(existing);

    double total = 0;
    for (final it in items) {
      total += it.lineTotal;
    }
    if (total <= 0) {
      throw Exception('Bill total must be greater than zero.');
    }

    try {
      await _db.collection('bills').doc(id).update({
        'items': items.map((e) => e.toJson()).toList(),
        'total': total,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': _currentUser!.id,
      });
    } on FirebaseException catch (e) {
      throw Exception(
        e.message?.isNotEmpty == true ? e.message! : 'Could not update bill.',
      );
    }

    final updated = existing.copyWith(items: items, total: total);
    _billCacheById[id] = updated;
    final idx = _bills.indexWhere((b) => b.id == id);
    if (idx >= 0) {
      _bills[idx] = updated;
    }
    notifyListeners();
    return updated;
  }

  Future<void> deleteBill(String id) async {
    if (!canDelete) throw Exception('No delete permission.');
    final existing = getBill(id);
    if (existing == null) throw Exception('Bill not found.');
    if (!canModifyBill(existing)) {
      throw Exception('You can only delete your own bills.');
    }
    _assertStaffCanChangeBillContent(existing);
    try {
      await _db.collection('bills').doc(id).delete();
    } on FirebaseException catch (e) {
      throw Exception(
        e.message?.isNotEmpty == true ? e.message! : 'Could not delete bill.',
      );
    }
    _billCacheById.remove(id);
    _bills.removeWhere((b) => b.id == id);

    if (existing.billNoNum > 0) {
      final counterRef = _db.collection('counters').doc('bills');
      final freedNo = existing.billNoNum;
      await _db.runTransaction((tx) async {
        final snap = await tx.get(counterRef);
        final data = snap.data() ?? {};
        final next = (data['next'] as int?) ?? 1;
        final freed = _parseFreedNos(data['freed']);
        if (freedNo < next && !freed.contains(freedNo)) {
          freed.add(freedNo);
          freed.sort();
          tx.set(counterRef, {'freed': freed}, SetOptions(merge: true));
        }
      });
      if (freedNo < _nextBillNo && !_freedBillNos.contains(freedNo)) {
        _freedBillNos.add(freedNo);
        _freedBillNos.sort();
      }
    }

    notifyListeners();
  }

  Future<Bill> setBillPaymentStatus({
    required String id,
    required bool paid,
  }) async {
    if (_currentUser?.isAdmin != true) {
      throw Exception('Only admin can mark bills paid or unpaid.');
    }
    final existing = getBill(id);
    if (existing == null) throw Exception('Bill not found.');

    final status = paid ? 'paid' : 'unpaid';
    if (existing.paymentStatus == status) return existing;

    try {
      await _db.collection('bills').doc(id).update({
        'paymentStatus': status,
        'paymentStatusAt': FieldValue.serverTimestamp(),
        'paymentStatusBy': _currentUser!.id,
      });
    } on FirebaseException catch (e) {
      throw Exception(
        e.message?.isNotEmpty == true
            ? e.message!
            : 'Could not update payment status.',
      );
    }

    final updated = existing.copyWith(paymentStatus: status);
    _billCacheById[id] = updated;
    final idx = _bills.indexWhere((b) => b.id == id);
    if (idx >= 0) {
      _bills[idx] = updated;
    }
    notifyListeners();
    return updated;
  }

  Future<Receipt> updateReceipt({
    required String id,
    required String name,
    required String village,
    required double amount,
    required String payMode,
    required String cheque,
    String whatsapp = '',
  }) async {
    if (!canEdit) throw Exception('No edit permission.');
    _ensureCashAmountAllowed(payMode, amount);
    ensureSignatureReadyForSave();
    final existing = getReceipt(id);
    if (existing == null) throw Exception('Receipt not found.');
    if (!_canAccessReceipt(existing)) {
      throw Exception('You can only edit your own receipts.');
    }

    final updated = existing.copyWith(
      name: name.trim(),
      village: village.trim(),
      amount: amount,
      amountWords: amountToWords(amount),
      payMode: payMode,
      cheque: cheque.trim(),
      whatsapp: whatsapp.trim(),
    );

    await _db.collection('receipts').doc(id).update({
      'name': updated.name,
      'village': updated.village,
      'amount': updated.amount,
      'amountWords': updated.amountWords,
      'payMode': updated.payMode,
      'cheque': updated.cheque,
      'whatsapp': updated.whatsapp,
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': _currentUser!.id,
    });
    return updated;
  }

  Future<void> deleteReceipt(String id) async {
    if (!canDelete) throw Exception('No delete permission.');
    final existing = getReceipt(id);
    if (existing == null) throw Exception('Receipt not found.');
    if (!_canAccessReceipt(existing)) {
      throw Exception('You can only delete your own receipts.');
    }
    await _db.collection('receipts').doc(id).delete();
    if (existing.receiptNoNum <= 0) return;

    final counterRef = _db.collection('counters').doc('receipts');
    final freedNo = existing.receiptNoNum;
    await _db.runTransaction((tx) async {
      final snap = await tx.get(counterRef);
      final data = snap.data() ?? {};
      final next = (data['next'] as int?) ?? 1;
      final freed = List<int>.from(
        (data['freed'] as List?)?.map((e) => (e as num).toInt()) ??
            const <int>[],
      );
      if (freedNo < next && !freed.contains(freedNo)) {
        freed.add(freedNo);
        freed.sort();
        tx.set(counterRef, {'freed': freed}, SetOptions(merge: true));
      }
    });
  }

  Receipt? getReceipt(String id) {
    try {
      final r = _receipts.firstWhere((r) => r.id == id);
      if (!_canAccessReceipt(r)) return null;
      return r;
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _clearSessionListeners();
    super.dispose();
  }
}

