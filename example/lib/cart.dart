/// Returns the total price of all items in the cart.
int cartTotal(List<int> prices) =>
    prices.fold(0, (total, price) => total + price);
