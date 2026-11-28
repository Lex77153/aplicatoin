import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';


// ======================================================================
// ТОЧКА ВХОДА И КОРНЕВОЙ ВИДЖЕТ
// ======================================================================

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppStorage.init(); // тема и сохранённая корзина читаются до первого кадра
  runApp(const AltynBazarApp());
}

class AltynBazarApp extends StatelessWidget {
  const AltynBazarApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Провайдеры стоят ВЫШЕ MaterialApp, поэтому AuthCubit и CartBloc
    // доступны на всех маршрутах (Login, Catalog, Cart) — один и тот же экземпляр.
    return MultiBlocProvider(
      providers: [
        BlocProvider<AuthCubit>(create: (_) => AuthCubit()),
        BlocProvider<CartBloc>(
          create: (_) => CartBloc(initialItems: AppStorage.readCart()),
        ),
      ],
      child: ValueListenableBuilder<bool>(
        valueListenable: AppStorage.darkMode,
        builder: (context, isDark, _) {
          return MaterialApp(
            title: 'Altyn Bazar',
            debugShowCheckedModeBanner: false,
            scrollBehavior: AppScrollBehavior(),
            theme: buildAppTheme(Brightness.light),
            darkTheme: buildAppTheme(Brightness.dark),
            themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
            home: const LoginScreen(),
          );
        },
      ),
    );
  }
}

class AppScrollBehavior extends MaterialScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
      };
}

class AppColors {
  final Color background;
  final Color surface;
  final Color primary;
  final Color accent;
  final Color muted;
  final Color border;

  const AppColors({
    required this.background,
    required this.surface,
    required this.primary,
    required this.accent,
    required this.muted,
    required this.border,
  });

  static const AppColors light = AppColors(
    background: Color(0xFFFAFAFA),
    surface: Colors.white,
    primary: Color(0xFF111111),
    accent: Color(0xFF0066CC),
    muted: Color(0xFF767676),
    border: Color(0xFFE5E5E5),
  );

  static const AppColors dark = AppColors(
    background: Color(0xFF0F0F10),
    surface: Color(0xFF1A1A1C),
    primary: Color(0xFFF2F2F2),
    accent: Color(0xFF4DA3FF),
    muted: Color(0xFF9A9AA0),
    border: Color(0xFF2E2E32),
  );

  static AppColors of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

ThemeData buildAppTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? AppColors.dark : AppColors.light;

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    scaffoldBackgroundColor: c.background,
    colorScheme: ColorScheme.fromSeed(
      seedColor: c.primary,
      brightness: brightness,
      primary: c.primary,
      onPrimary: c.surface,
      surface: c.surface,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.surface,
      foregroundColor: c.primary,
      elevation: 0,
      centerTitle: false,
      scrolledUnderElevation: 0.5,
      surfaceTintColor: Colors.transparent,
    ),
  );
}

class AppStorage {
  static const String keyDarkMode = 'app_theme_dark_mode';
  static const String keyCart = 'cart_json_list';
  static const String keyProductsCache = 'products_cache_json';

  static late final SharedPreferences prefs;
  static late final ValueNotifier<bool> darkMode;

  static Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    darkMode = ValueNotifier<bool>(prefs.getBool(keyDarkMode) ?? false);
  }

  static Future<void> setDarkMode(bool value) async {
    darkMode.value = value; // мгновенно меняем тему в UI
    await prefs.setBool(keyDarkMode, value);
  }

  static List<CartItem> readCart() {
    final raw = prefs.getString(keyCart);
    if (raw == null || raw.isEmpty) return [];

    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((item) => CartItem.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveCart(List<CartItem> items) async {
    final encoded = jsonEncode(items.map((i) => i.toJson()).toList());
    await prefs.setString(keyCart, encoded);
  }

  static List<Product> readCachedProducts() {
    final raw = prefs.getString(keyProductsCache);
    if (raw == null || raw.isEmpty) return [];

    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((item) => Product.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> cacheProducts(String rawJson) async {
    await prefs.setString(keyProductsCache, rawJson);
  }
}


class Product extends Equatable {
  final int id;
  final String title;
  final double price;
  final String description;
  final String category;
  final String imageUrl;
  final double rating;
  final int reviewCount;

  const Product({
    required this.id,
    required this.title,
    required this.price,
    required this.description,
    required this.category,
    required this.imageUrl,
    required this.rating,
    required this.reviewCount,
  });

  factory Product.fromJson(Map<String, dynamic> json) {
    final ratingMap = json['rating'] as Map<String, dynamic>?;

    return Product(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: json['title']?.toString() ?? '',
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      description: json['description']?.toString() ?? '',
      category: json['category']?.toString() ?? '',
      imageUrl: json['image']?.toString() ?? '',
      rating: (ratingMap?['rate'] as num?)?.toDouble() ?? 0.0,
      reviewCount: (ratingMap?['count'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'price': price,
        'description': description,
        'category': category,
        'image': imageUrl,
        'rating': {'rate': rating, 'count': reviewCount},
      };

  String get categoryLabel {
    switch (category.toLowerCase()) {
      case "men's clothing":
        return 'Ерлер киімі';
      case "women's clothing":
        return 'Әйелдер киімі';
      case 'jewelery':
        return 'Зергерлік бұйымдар';
      case 'electronics':
        return 'Электроника';
      default:
        return category;
    }
  }

  @override
  List<Object?> get props => [
        id,
        title,
        price,
        description,
        category,
        imageUrl,
        rating,
        reviewCount,
      ];
}

class CartItem extends Equatable {
  final Product product;
  final int quantity;

  const CartItem({required this.product, required this.quantity});

  CartItem copyWith({int? quantity}) {
    return CartItem(product: product, quantity: quantity ?? this.quantity);
  }

  Map<String, dynamic> toJson() => {
        'product': product.toJson(),
        'quantity': quantity,
      };

  factory CartItem.fromJson(Map<String, dynamic> json) {
    return CartItem(
      product: Product.fromJson(json['product'] as Map<String, dynamic>),
      quantity: (json['quantity'] as num?)?.toInt() ?? 1,
    );
  }

  @override
  List<Object?> get props => [product, quantity];
}

abstract class AuthState extends Equatable {
  const AuthState();

  @override
  List<Object?> get props => [];
}

class AuthInitial extends AuthState {
  const AuthInitial();
}

class AuthLoading extends AuthState {
  const AuthLoading();
}

class AuthSuccess extends AuthState {
  final String username;
  final String email;

  const AuthSuccess({required this.username, required this.email});

  @override
  List<Object?> get props => [username, email];
}

class AuthError extends AuthState {
  final String message;

  const AuthError(this.message);

  @override
  List<Object?> get props => [message];
}

class AuthCubit extends Cubit<AuthState> {
  AuthCubit() : super(const AuthInitial());

  static const Map<String, String> _users = {
  'almas@narxoz.kz': '123456',
  'daniyal.meiram@narxoz.kz': '777777',
  'teacher@narxoz.kz': 'qwerty',
  'admin@narxoz.kz': 'adminadmin',
};

  Future<void> login(String email, String password) async {
    if (state is AuthLoading) return; 

    emit(const AuthLoading());

    await Future<void>.delayed(const Duration(milliseconds: 1500));

    final cleanEmail = email.trim().toLowerCase();

    if (cleanEmail.isEmpty || password.isEmpty) {
      emit(const AuthError('Email мен құпиясөзді енгізіңіз'));
      return;
    }

    if (_users.containsKey(cleanEmail) && _users[cleanEmail] == password) {
      emit(AuthSuccess(
        username: cleanEmail.split('@').first,
        email: cleanEmail,
      ));
    } else {
      emit(const AuthError('Email немесе құпиясөз қате'));
    }
  }

  void logout() => emit(const AuthInitial());
}


abstract class CartEvent extends Equatable {
  const CartEvent();

  @override
  List<Object?> get props => [];
}

class AddProductEvent extends CartEvent {
  final Product product;

  const AddProductEvent(this.product);

  @override
  List<Object?> get props => [product];
}

class RemoveProductEvent extends CartEvent {
  final int productId;

  const RemoveProductEvent(this.productId);

  @override
  List<Object?> get props => [productId];
}

class ClearCartEvent extends CartEvent {
  const ClearCartEvent();
}

class CartState extends Equatable {
  final List<CartItem> items;
  final double totalPrice;
  final int count;

  const CartState({
    this.items = const [],
    this.totalPrice = 0,
    this.count = 0,
  });

  factory CartState.fromItems(List<CartItem> items) {
    return CartState(
      items: List<CartItem>.unmodifiable(items),
      totalPrice: items.fold<double>(
        0,
        (sum, i) => sum + i.product.price * i.quantity,
      ),
      count: items.fold<int>(0, (sum, i) => sum + i.quantity),
    );
  }

  @override
  List<Object?> get props => [items, totalPrice, count];
}


class CartBloc extends Bloc<CartEvent, CartState> {
  CartBloc({List<CartItem> initialItems = const []})
      : super(CartState.fromItems(initialItems)) {
    on<AddProductEvent>(_onAdd);
    on<RemoveProductEvent>(_onRemove);
    on<ClearCartEvent>(_onClear);
  }

  void _onAdd(AddProductEvent event, Emitter<CartState> emit) {
    final items = List<CartItem>.from(state.items);
    final index = items.indexWhere((i) => i.product.id == event.product.id);

    if (index == -1) {
      items.add(CartItem(product: event.product, quantity: 1));
    } else {
      items[index] = items[index].copyWith(quantity: items[index].quantity + 1);
    }
    emit(CartState.fromItems(items));
  }

  void _onRemove(RemoveProductEvent event, Emitter<CartState> emit) {
    final items =
        state.items.where((i) => i.product.id != event.productId).toList();
    emit(CartState.fromItems(items));
  }

  void _onClear(ClearCartEvent event, Emitter<CartState> emit) {
    emit(const CartState());
  }

  /// Любое изменение корзины автоматически сохраняется на диск,
  /// поэтому после перезапуска приложения корзина восстанавливается.
  @override
  void onChange(Change<CartState> change) {
    super.onChange(change);
    unawaited(AppStorage.saveCart(change.nextState.items));
  }
}


class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    context
        .read<AuthCubit>()
        .login(_emailController.text, _passwordController.text);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: BlocConsumer<AuthCubit, AuthState>(
                listener: (context, state) {
                  if (state is AuthError) {
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text(state.message),
                          backgroundColor: Colors.red,
                          behavior: SnackBarBehavior.floating,
                          duration: const Duration(seconds: 3),
                        ),
                      );
                  } else if (state is AuthSuccess) {
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const CatalogScreen(),
                      ),
                    );
                  }
                },
                builder: (context, state) {
                  final isLoading = state is AuthLoading;

                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: c.primary,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Icon(Icons.storefront_rounded,
                              color: c.surface, size: 32),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Altyn Bazar',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                          color: c.primary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Жүйеге кіріңіз',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14, color: c.muted),
                      ),
                      const SizedBox(height: 28),
                      TextField(
                        controller: _emailController,
                        enabled: !isLoading,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        cursorColor: c.primary,
                        style: TextStyle(fontSize: 14, color: c.primary),
                        decoration: _inputDecoration(
                          c,
                          hint: 'Электрондық пошта',
                          icon: Icons.mail_outline_rounded,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _passwordController,
                        enabled: !isLoading,
                        obscureText: _obscurePassword,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                        cursorColor: c.primary,
                        style: TextStyle(fontSize: 14, color: c.primary),
                        decoration: _inputDecoration(
                          c,
                          hint: 'Құпиясөз',
                          icon: Icons.lock_outline_rounded,
                          suffix: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: 20,
                              color: c.muted,
                            ),
                            onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        height: 50,
                        child: isLoading
                            ? Center(
                                child: CircularProgressIndicator(
                                  color: c.primary,
                                  strokeWidth: 2.5,
                                ),
                              )
                            : ElevatedButton(
                                onPressed: _submit,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: c.primary,
                                  foregroundColor: c.surface,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                child: const Text(
                                  'Кіру',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                      ),
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: c.border),
                        ),
                        child: Text(
                          'Тест: daniyal.meiram@narxoz.kz / 777777',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: c.muted),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

InputDecoration _inputDecoration(
  AppColors c, {
  required String hint,
  required IconData icon,
  Widget? suffix,
}) {
  OutlineInputBorder outline(Color color, double width) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: color, width: width),
      );

  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: c.muted, fontSize: 14),
    prefixIcon: Icon(icon, size: 20, color: c.muted),
    suffixIcon: suffix,
    filled: true,
    fillColor: c.surface,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: outline(c.border, 1),
    enabledBorder: outline(c.border, 1),
    disabledBorder: outline(c.border, 1),
    focusedBorder: outline(c.primary, 1.2),
  );
}

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  static const String _apiUrl = 'https://fakestoreapi.com/products';

  List<Product> _products = [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final cached = AppStorage.readCachedProducts();
    if (cached.isNotEmpty) {
      _products = cached;
      _isLoading = false;
    }

    _fetchProducts();
  }

  Future<void> _fetchProducts() async {
    setState(() {
      _isLoading = _products.isEmpty;
      _errorMessage = null;
    });

    try {
      final response = await http
          .get(Uri.parse(_apiUrl))
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final List decodedList = jsonDecode(response.body);
        final parsedProducts = decodedList
            .map((item) => Product.fromJson(item as Map<String, dynamic>))
            .toList();

        unawaited(AppStorage.cacheProducts(response.body));

        if (!mounted) return;
        setState(() {
          _products = parsedProducts;
          _isLoading = false;
        });
      } else {
        throw Exception('HTTP ошибка: ${response.statusCode}');
      }
    } on TimeoutException {
      _handleFetchError('Уақыт шектеуі асып кетті (Timeout).');
    } catch (e) {
      _handleFetchError('Желі байланысы жоқ (Offline).');
    }
  }

  void _handleFetchError(String message) {
    if (!mounted) return;

    final hasData = _products.isNotEmpty;
    setState(() {
      _isLoading = false;
      _errorMessage = hasData ? null : message;
    });

    if (hasData) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$message Сақталған деректер көрсетілді.'),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  void _addToCart(Product product) {
    context.read<CartBloc>().add(AddProductEvent(product));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Себетке қосылды'),
          duration: Duration(milliseconds: 1200),
        ),
      );
  }

  void _logout() {
    context.read<AuthCubit>().logout();
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Altyn Bazar',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 20,
            letterSpacing: -0.5,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Қараңғы режим (Dark Mode)',
            icon: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              size: 22,
            ),
            onPressed: () => AppStorage.setDarkMode(!isDark),
          ),
          IconButton(
            tooltip: 'Шығу',
            icon: const Icon(Icons.logout_rounded, size: 22),
            onPressed: _logout,
          ),
          BlocBuilder<CartBloc, CartState>(
            buildWhen: (prev, curr) => prev.count != curr.count,
            builder: (context, state) {
              return IconButton(
                tooltip: 'Себет',
                icon: Badge.count(
                  count: state.count,
                  isLabelVisible: state.count > 0,
                  child: const Icon(Icons.shopping_bag_outlined, size: 24),
                ),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const CartScreen()),
                  );
                },
              );
            },
          ),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: c.border, height: 1),
        ),
      ),
      body: Column(
        children: [
          BlocBuilder<AuthCubit, AuthState>(
            builder: (context, state) {
              if (state is! AuthSuccess) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Сәлем, ${state.username}',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: c.primary,
                    ),
                  ),
                ),
              );
            },
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    final c = AppColors.of(context);

    if (_isLoading) {
      return Center(
        child: CircularProgressIndicator(color: c.primary, strokeWidth: 2),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.wifi_off_rounded, size: 40, color: c.muted),
              const SizedBox(height: 16),
              Text(
                _errorMessage!,
                style: TextStyle(
                  color: c.primary,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _fetchProducts,
                style: ElevatedButton.styleFrom(
                  backgroundColor: c.primary,
                  foregroundColor: c.surface,
                ),
                child: const Text('Retry Connection'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: c.primary,
      backgroundColor: c.surface,
      onRefresh: _fetchProducts,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: _products.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final product = _products[index];
          return _ProductCard(
            product: product,
            onAdd: () => _addToCart(product),
          );
        },
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  final Product product;
  final VoidCallback onAdd;

  const _ProductCard({required this.product, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border, width: 1),
      ),
      child: Row(
        children: [
          Container(
            width: 72,
            height: 72,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Image.network(
              product.imageUrl,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) =>
                  Icon(Icons.broken_image, color: c.muted),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.categoryLabel.toUpperCase(),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: c.muted,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  product.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: c.primary,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '\$${product.price.toStringAsFixed(2)}',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: c.primary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              const Icon(Icons.star_rounded,
                                  size: 14, color: Colors.amber),
                              const SizedBox(width: 2),
                              Text(
                                '${product.rating}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: c.muted,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 34,
                      child: ElevatedButton.icon(
                        onPressed: onAdd,
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('Қосу'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: c.primary,
                          foregroundColor: c.surface,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          textStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ======================================================================
// ЭКРАН 3: Cart
// ======================================================================

class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Себет',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 18,
            letterSpacing: -0.3,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: c.border, height: 1),
        ),
      ),
      body: BlocBuilder<CartBloc, CartState>(
        builder: (context, state) {
          if (state.items.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.shopping_bag_outlined, size: 40, color: c.muted),
                  const SizedBox(height: 12),
                  Text(
                    'Себет бос',
                    style: TextStyle(fontSize: 14, color: c.muted),
                  ),
                ],
              ),
            );
          }

          return Column(
            children: [
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: state.items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final item = state.items[index];
                    return _CartTile(
                      key: ValueKey(item.product.id),
                      item: item,
                    );
                  },
                ),
              ),
              _CartSummary(state: state),
            ],
          );
        },
      ),
    );
  }
}

class _CartSummary extends StatelessWidget {
  final CartState state;

  const _CartSummary({required this.state});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.border, width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Тауарлар саны',
                  style: TextStyle(fontSize: 13, color: c.muted),
                ),
                Text(
                  '${state.count}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Барлығы',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: c.muted,
                  ),
                ),
                Text(
                  '\$${state.totalPrice.toStringAsFixed(2)}',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: c.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: OutlinedButton.icon(
                onPressed: () =>
                    context.read<CartBloc>().add(const ClearCartEvent()),
                icon: const Icon(Icons.delete_sweep_outlined, size: 20),
                label: const Text('Барлығын тазалау (Clear All)'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.primary,
                  side: BorderSide(color: c.border),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CartTile extends StatelessWidget {
  final CartItem item;

  const _CartTile({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final product = item.product;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Image.network(
              product.imageUrl,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) =>
                  Icon(Icons.broken_image, color: c.muted),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c.primary,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '\$${(product.price * item.quantity).toStringAsFixed(2)}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: c.primary,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      '× ${item.quantity}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: c.muted,
                      ),
                    ),
                    const SizedBox(width: 10),
                    InkWell(
                      onTap: () => context
                          .read<CartBloc>()
                          .add(AddProductEvent(product)),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: c.border),
                        ),
                        child: Icon(Icons.add_rounded,
                            size: 16, color: c.primary),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Жою',
            icon: Icon(Icons.delete_outline_rounded, color: c.muted, size: 22),
            onPressed: () =>
                context.read<CartBloc>().add(RemoveProductEvent(product.id)),
          ),
        ],
      ),
    );
  }
}