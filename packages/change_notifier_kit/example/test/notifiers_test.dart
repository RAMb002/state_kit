import 'package:change_notifier_kit_example/data/cart.dart';
import 'package:change_notifier_kit_example/data/models.dart';
import 'package:change_notifier_kit_example/data/shop_api.dart';
import 'package:change_notifier_kit_example/data/shop_exceptions.dart';
import 'package:change_notifier_kit_example/examples/async/catalog_example.dart';
import 'package:change_notifier_kit_example/examples/recipes/wishlist_example.dart';
import 'package:change_notifier_kit_example/examples/resources/review_form_example.dart';
import 'package:change_notifier_kit_example/examples/state/cart_example.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:state_test/state_test.dart';

/// Tests the notifiers of the app without its widgets.
void main() {
  group('CartNotifier', () {
    testStates(
      'counts the products that are added and removed',
      build: CartNotifier.new,
      act: (cart) {
        cart.add(lamp);
        cart.add(lamp);
        cart.remove(lamp);
      },
      expect: () => [hasItems(1), hasItems(2), hasItems(1)],
    );

    testStates(
      'is empty after the checkout',
      build: CartNotifier.new,
      setUp: (cart) => cart.add(lamp),
      act: (cart) => cart.checkout(),
      expect: () => [hasItems(0)],
    );
  });

  group('CatalogNotifier', () {
    testStates(
      'loads the products',
      build: () => CatalogNotifier(FakeShopApi()),
      expect: () => [
        isAsyncData([lamp]),
      ],
    );

    testStates(
      'shows an error when the device is offline',
      build: () => CatalogNotifier(FakeShopApi(isOffline: true)),
      expect: () => [isAsyncError(isA<OfflineException>())],
    );
  });

  group('WishlistNotifier', () {
    testStates(
      'fills the heart at once, and empties it when saving fails',
      build: () => WishlistNotifier(FakeShopApi(canSave: false)),
      setUp: (wishlist) => wishlist.ensureLoaded(),
      act: (wishlist) => wishlist.toggleFavorite(lamp),
      expect: () => [
        isAsyncData([isLamp(isFavorite: true)]),
        isAsyncData([isLamp(isFavorite: false)]),
      ],
    );

    testStates(
      'reports that saving failed',
      build: () => WishlistNotifier(FakeShopApi(canSave: false)),
      setUp: (wishlist) => wishlist.ensureLoaded(),
      source: (wishlist) => wishlist.favoriteMutation,
      act: (wishlist) => wishlist.toggleFavorite(lamp),
      expect: () => [
        isMutationLoading(),
        isMutationError(isA<ServerException>()),
      ],
    );
  });

  group('ReviewFormNotifier', () {
    late FakeShopApi api;

    testStates(
      'posts the review',
      build: () => ReviewFormNotifier(api = FakeShopApi(), lamp),
      setUp: (form) {
        form.rating.state = 5;
        form.comment.state = 'Great light';
      },
      source: (form) => form.submitMutation,
      act: (form) => form.submit(),
      expect: () => [isMutationLoading(), isMutationSuccess()],
      verify: (form) {
        final Review review = api.reviews.single;
        expect(review.productId, lamp.id);
        expect(review.rating, 5);
        expect(review.comment, 'Great light');
      },
    );
  });
}

/// An API that answers at once, so the tests are fast.
class FakeShopApi extends Fake implements ShopApi {
  FakeShopApi({this.isOffline = false, this.canSave = true});

  final bool isOffline;
  final bool canSave;

  final List<Review> reviews = <Review>[];

  @override
  Future<List<Product>> fetchProducts({
    String query = '',
    Category? category,
    int offset = 0,
    int limit = 20,
  }) async {
    if (isOffline) throw const OfflineException();
    return [lamp];
  }

  @override
  Future<void> setFavorite(int id, {required bool isFavorite}) async {
    if (!canSave) throw const ServerException();
  }

  @override
  Future<void> submitReview(Review review) async {
    if (!canSave) throw const ServerException();
    reviews.add(review);
  }
}

const Product lamp = Product(
  id: 1,
  name: 'Desk Lamp',
  category: Category.home,
  price: 40,
  rating: 4.5,
);

Matcher hasItems(int count) {
  return isA<Cart>().having((cart) => cart.itemCount, 'itemCount', count);
}

Matcher isLamp({required bool isFavorite}) {
  return isA<Product>()
      .having((product) => product.name, 'name', lamp.name)
      .having((product) => product.isFavorite, 'isFavorite', isFavorite);
}
