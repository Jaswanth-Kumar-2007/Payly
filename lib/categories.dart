import 'package:flutter/material.dart';

class Cat {
  final IconData icon;
  final Color color;
  final List<String> subs;
  const Cat(this.icon, this.color, this.subs);
}

/// Top-level expense categories with sub-categories for the group splitter.
const Map<String, Cat> kCategories = {
  'Vehicle': Cat(Icons.directions_car, Color(0xFF1E88E5), ['Bus', 'Bike', 'Car', 'Auto', 'Taxi', 'Train', 'Metro', 'Flight', 'Fuel', 'Toll', 'Parking']),
  'Food': Cat(Icons.restaurant, Color(0xFFEF6C00), ['Biryani', 'Meals', 'Ice cream', 'Tea', 'Coffee', 'Pizza', 'Burger', 'Snacks', 'Juice', 'Dessert', 'Breakfast']),
  'Stay': Cat(Icons.hotel, Color(0xFF8E24AA), ['Hotel', 'Hostel', 'Resort', 'Homestay', 'Rent']),
  'Shopping': Cat(Icons.shopping_bag, Color(0xFFD81B60), ['Clothes', 'Gifts', 'Electronics', 'Souvenirs', 'Groceries']),
  'Fun': Cat(Icons.celebration, Color(0xFF43A047), ['Movie', 'Games', 'Tickets', 'Park', 'Party']),
  'Bills': Cat(Icons.receipt_long, Color(0xFF546E7A), ['Electricity', 'Water', 'Internet', 'Mobile', 'Gas']),
  'Health': Cat(Icons.medical_services, Color(0xFFE53935), ['Medicine', 'Doctor', 'Tests']),
  'Other': Cat(Icons.category, Color(0xFF757575), []),
};

const Map<String, IconData> _subIcons = {
  'Bus': Icons.directions_bus,
  'Bike': Icons.two_wheeler,
  'Car': Icons.directions_car,
  'Auto': Icons.electric_rickshaw,
  'Taxi': Icons.local_taxi,
  'Train': Icons.train,
  'Metro': Icons.subway,
  'Flight': Icons.flight,
  'Fuel': Icons.local_gas_station,
  'Toll': Icons.toll,
  'Parking': Icons.local_parking,
  'Biryani': Icons.rice_bowl,
  'Meals': Icons.lunch_dining,
  'Ice cream': Icons.icecream,
  'Tea': Icons.emoji_food_beverage,
  'Coffee': Icons.coffee,
  'Pizza': Icons.local_pizza,
  'Burger': Icons.fastfood,
  'Snacks': Icons.cookie,
  'Juice': Icons.local_drink,
  'Dessert': Icons.cake,
  'Breakfast': Icons.free_breakfast,
  'Hotel': Icons.hotel,
  'Hostel': Icons.bed,
  'Resort': Icons.pool,
  'Homestay': Icons.cottage,
  'Rent': Icons.home,
  'Clothes': Icons.checkroom,
  'Gifts': Icons.card_giftcard,
  'Electronics': Icons.devices,
  'Souvenirs': Icons.storefront,
  'Groceries': Icons.shopping_basket,
  'Movie': Icons.movie,
  'Games': Icons.sports_esports,
  'Tickets': Icons.confirmation_number,
  'Park': Icons.park,
  'Party': Icons.celebration,
  'Electricity': Icons.bolt,
  'Water': Icons.water_drop,
  'Internet': Icons.wifi,
  'Mobile': Icons.smartphone,
  'Gas': Icons.local_fire_department,
  'Medicine': Icons.medication,
  'Doctor': Icons.local_hospital,
  'Tests': Icons.biotech,
};

IconData subIcon(String sub, String cat) => _subIcons[sub] ?? (kCategories[cat]?.icon ?? Icons.label);
Color catColor(String cat) => kCategories[cat]?.color ?? const Color(0xFF5B2EA6);
