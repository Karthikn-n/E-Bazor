import 'dart:async';
import 'dart:math';
import 'package:Ebozor/utils/string_extenstion.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:Ebozor/utils/helper_utils.dart';
import 'package:Ebozor/utils/phone_number_helper.dart';
import 'package:Ebozor/ui/screens/widgets/dialogs/save_to_favorite_bottom_sheet.dart';
import 'package:Ebozor/data/cubits/favorite/favorite_cubit.dart';
import 'package:Ebozor/data/cubits/favorite/manage_fav_cubit.dart';
import 'package:Ebozor/data/repositories/favourites_repository.dart';
import 'package:Ebozor/app/routes.dart';
import 'package:Ebozor/data/cubits/item/fetch_item_from_category_cubit.dart';
import 'package:Ebozor/data/cubits/category/fetch_sub_categories_cubit.dart';
import 'package:Ebozor/data/model/category_model.dart';
import 'package:Ebozor/data/repositories/category_repository.dart';
import 'package:Ebozor/data/repositories/item/item_repository.dart';
import 'package:Ebozor/ui/theme/theme.dart';
import 'package:Ebozor/utils/constant.dart';
import 'package:Ebozor/utils/LocalStoreage/hive_utils.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:Ebozor/utils/app_icon.dart';
import 'package:Ebozor/data/model/item/item_model.dart';
import 'package:Ebozor/data/model/item_filter_model.dart';

import 'package:Ebozor/utils/extensions/extensions.dart';
import 'package:Ebozor/utils/ApiService/api.dart';

import 'package:Ebozor/utils/responsiveSize.dart';
import 'package:Ebozor/utils/ui_utils.dart';
import 'package:Ebozor/ui/screens/widgets/errors/no_data_found.dart';
import 'package:Ebozor/ui/screens/main_activity.dart';
import 'package:Ebozor/data/cubits/saved_search/fetch_saved_searches_cubit.dart';
import 'package:Ebozor/ui/screens/widgets/animated_routes/blur_page_route.dart';
import 'package:Ebozor/ui/screens/widgets/bottom_sheets/save_search_bottom_sheet.dart';
import 'package:Ebozor/ui/screens/widgets/shimmerLoadingContainer.dart';
import 'package:Ebozor/ui/screens/chat/chat_screen.dart';
import 'package:Ebozor/data/cubits/chat/load_chat_messages.dart';
import 'package:Ebozor/data/cubits/chat/delete_message_cubit.dart';

class ItemsList extends StatefulWidget {
  final String categoryId, categoryName;
  final String? categorySlug;
  final String? initialSearch;
  final List<String>? categoryIds;
  final List<CategoryModel>? selectedCategoryChain;
  final ItemFilterModel? appliedFilter;
  final FilterCategory? filterConfiguration;

  const ItemsList(
      {super.key,
      required this.categoryId,
      required this.categoryName,
      this.categorySlug,
      this.initialSearch,
      this.categoryIds,
      this.selectedCategoryChain,
      this.appliedFilter,
      this.filterConfiguration});

  @override
  ItemsListState createState() => ItemsListState();

  static Route route(RouteSettings routeSettings) {
    Map? arguments = routeSettings.arguments as Map?;
    return BlurredRouter(
      builder: (_) => ItemsList(
        categoryId: (arguments?['catID'] ?? arguments?['categoryId'] ?? "").toString(),
        categoryName: (arguments?['catName'] ?? arguments?['categoryName'] ?? "").toString(),
        categorySlug: arguments?['categorySlug']?.toString() ??
            arguments?['catSlug']?.toString(),
        initialSearch: arguments?['search']?.toString(),
        categoryIds: arguments?['categoryIds'] != null
            ? List<String>.from(arguments!['categoryIds'])
            : [],
        selectedCategoryChain:
            arguments?['selectedCategoryChain'] as List<CategoryModel>?,
        appliedFilter: arguments?['appliedFilter'] as ItemFilterModel?,
        filterConfiguration:
            arguments?['filterConfiguration'] as FilterCategory?,
      ),
    );
  }
}

class ItemsListState extends State<ItemsList> {
  late ScrollController controller;
  static TextEditingController searchController = TextEditingController();
  bool isFocused = false;
  bool isList = true;
  String previousSearchQuery = "";
  Timer? _searchDelay;
  String? sortBy;
  ItemFilterModel? filter;

  // For dynamic filtering
  late List<CategoryModel> _currentChain;
  late final FetchSubCategoriesCubit _chipFilterCubit;
  List<String> _currentCategoryIds = [];
  FilterCategory? _propertyFilterConfiguration;
  final Set<int> _deactivatingHiringItemIds = <int>{};

  bool _showVerifiedOnly = false;

  String _selectedRentSaleLabel = "Rent";
  String _selectedPropertyTypeLabel = "Property Type";
  String _selectedRoomsLabel = "Bedrooms";
  String _selectedBathroomsLabel = "Bathrooms";
  String _selectedPriceRangeLabel = "Price Range";
  String _selectedJobTypeLabel = "Job Type";
  String _selectedJobGenderLabel = "Gender";

  bool _isJobsVertical() {
    final catId = widget.categoryId;
    final catName = widget.categoryName.toLowerCase();
    final catIds = widget.categoryIds ?? [];
    if (catId == '4' ||
        catId == '356' ||
        catId == '357' ||
        catIds.contains('4') ||
        catIds.contains('356') ||
        catIds.contains('357') ||
        _currentCategoryIds.contains('4') ||
        _currentCategoryIds.contains('356') ||
        _currentCategoryIds.contains('357') ||
        catName.contains('job') ||
        catName.contains('recruit') ||
        catName.contains('talent')) {
      return true;
    }
    if (_currentChain.any((c) {
      final name = (c.name ?? '').toLowerCase();
      final slug = (c.slug ?? '').toLowerCase();
      final id = c.id?.toString() ?? '';
      return id == '4' ||
          id == '356' ||
          id == '357' ||
          name.contains('job') ||
          name.contains('recruit') ||
          name.contains('talent') ||
          slug.contains('job');
    })) {
      return true;
    }
    return false;
  }

  bool _isPropertyVertical() {
    if (_isJobsVertical()) return false;
    const propertyIds = ['65', '68', '139', '143', '144', '145', '146'];
    final catId = widget.categoryId;
    if (propertyIds.contains(catId)) return true;
    final catIds = widget.categoryIds ?? [];
    if (catIds.any((id) => propertyIds.contains(id))) return true;
    if (_currentCategoryIds.any((id) => propertyIds.contains(id))) return true;

    final catName = widget.categoryName.toLowerCase();
    if (catName.contains('property') ||
        catName.contains('residential') ||
        catName.contains('commercial') ||
        catName.contains('off-plan') ||
        catName.contains('off plan') ||
        (catName.contains('rent') && !catName.contains('car')) ||
        (catName.contains('sale') &&
            !catName.contains('car') &&
            !catName.contains('motor') &&
            !catName.contains('job'))) {
      return true;
    }
    if (_currentChain.any((c) {
      final name = (c.name ?? '').toLowerCase();
      final slug = (c.slug ?? '').toLowerCase();
      final id = c.id?.toString() ?? '';
      return propertyIds.contains(id) ||
          name.contains('property') ||
          name.contains('residential') ||
          name.contains('off-plan') ||
          (name.contains('rent') && !name.contains('car')) ||
          slug.contains('property') ||
          slug.contains('residential') ||
          slug.contains('off-plan') ||
          (slug.contains('rent') && !slug.contains('car'));
    })) {
      return true;
    }
    return false;
  }

  int get _activeCategoryId {
    final filterCategoryId = int.tryParse(filter?.categoryId ?? '');
    if (filterCategoryId != null && filterCategoryId > 0) {
      return filterCategoryId;
    }
    if (_currentCategoryIds.isNotEmpty) {
      final currentId = int.tryParse(_currentCategoryIds.last);
      if (currentId != null && currentId > 0) return currentId;
    }
    return int.tryParse(widget.categoryId) ?? 0;
  }

  String get _activeCategorySlug {
    final candidates = <String?>[
      filter?.categorySlug,
      _propertyFilterConfiguration?.slug,
      if (_currentChain.isNotEmpty) _currentChain.last.slug,
      widget.categorySlug,
    ];
    for (final candidate in candidates) {
      final slug = candidate?.trim() ?? '';
      if (slug.isNotEmpty) return slug;
    }
    return '';
  }

  String _normalizeFilterName(String name) {
    var normalized = name.trim();
    if (normalized.startsWith('filters[') && normalized.endsWith(']')) {
      normalized = normalized.substring(8, normalized.length - 1);
    }
    return normalized.trim().toLowerCase();
  }

  dynamic _customFilterValue(String fieldName) {
    final customFields = filter?.customFields;
    if (customFields == null) return null;
    final target = _normalizeFilterName(fieldName);
    for (final entry in customFields.entries) {
      if (_normalizeFilterName(entry.key) == target) return entry.value;
    }
    return null;
  }

  String? _singleCustomFilterValue(String fieldName) {
    final value = _customFilterValue(fieldName);
    if (value is Iterable) {
      final values = value.map((e) => e.toString()).toList();
      return values.isEmpty ? null : values.first;
    }
    final text = value?.toString().trim();
    return text == null || text.isEmpty ? null : text;
  }

  FilterItem? _propertyFilterByNames(List<String> names) {
    final filters =
        _propertyFilterConfiguration?.filters ?? const <FilterItem>[];
    final normalizedNames = names.map(_normalizeFilterName).toSet();
    for (final propertyFilter in filters) {
      final name = propertyFilter.name;
      if (name != null &&
          normalizedNames.contains(_normalizeFilterName(name))) {
        return propertyFilter;
      }
    }
    return null;
  }

  void _setCustomFilterValue(String fieldName, String? value) {
    final updatedCustom = Map<String, dynamic>.from(
      filter?.customFields ?? const <String, dynamic>{},
    );
    final target = _normalizeFilterName(fieldName);
    updatedCustom.removeWhere(
      (key, _) => _normalizeFilterName(key) == target,
    );
    if (value != null && value.trim().isNotEmpty) {
      updatedCustom[fieldName] = value.trim();
    }
    filter =
        (filter ?? ItemFilterModel(categoryId: _activeCategoryId.toString()))
            .copyWith(customFields: updatedCustom);
    Constant.itemFilter = filter;
  }

  void _setDynamicCustomFilterValue(String fieldName, dynamic value) {
    final updatedCustom = Map<String, dynamic>.from(
      filter?.customFields ?? const <String, dynamic>{},
    );
    final target = _normalizeFilterName(fieldName);
    updatedCustom.removeWhere(
      (key, _) => _normalizeFilterName(key) == target,
    );
    if (_isMeaningfulFilterValue(value)) {
      updatedCustom[fieldName] = value;
    }
    filter =
        (filter ?? ItemFilterModel(categoryId: _activeCategoryId.toString()))
            .copyWith(customFields: updatedCustom);
    Constant.itemFilter = filter;
  }

  List<FilterItem> get _apiQuickFilters {
    final items =
        (_propertyFilterConfiguration?.filters ?? const <FilterItem>[])
            .where((item) {
      final type = item.type?.toLowerCase() ?? 'button';
      return item.isActive &&
          (item.name?.trim().isNotEmpty ?? false) &&
          type != 'text' &&
          type != 'number' &&
          item.values.isNotEmpty;
    }).toList();
    items.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final visible = items.take(4).toList();
    final modelFilter = items.cast<FilterItem?>().firstWhere(
      (item) {
        final name = item?.name?.trim().toLowerCase();
        return name == 'model' || name == 'models';
      },
      orElse: () => null,
    );
    if (modelFilter != null && !visible.contains(modelFilter)) {
      if (visible.length == 4) visible.removeLast();
      visible.add(modelFilter);
    }
    return visible;
  }

  String _apiFilterLabel(FilterItem item) {
    final name = item.name?.trim() ?? 'Filter';
    final value = _customFilterValue(name);
    if (value is Iterable && value is! String) {
      final selected = value
          .map((entry) => entry.toString().trim())
          .where((entry) => entry.isNotEmpty)
          .toList();
      if (selected.isEmpty) return name;
      if (selected.length == 1) return '$name: ${selected.first}';
      return '$name (${selected.length})';
    }
    final selected = value?.toString().trim() ?? '';
    return selected.isEmpty ? name : '$name: $selected';
  }

  Future<void> _showApiQuickFilter(FilterItem item) async {
    final fieldName = item.name?.trim();
    if (fieldName == null || fieldName.isEmpty) return;

    final existing = _customFilterValue(fieldName);
    final type = item.type?.toLowerCase() ?? 'button';
    final isInput = type == 'text' || type == 'number' || item.values.isEmpty;
    final inputController = TextEditingController(
      text: existing is Iterable && existing is! String
          ? (existing.isEmpty ? '' : existing.first.toString())
          : existing?.toString() ?? '',
    );
    final selected = <String>{};
    if (existing is Iterable && existing is! String) {
      selected.addAll(existing.map((entry) => entry.toString()));
    } else if (existing != null && existing.toString().trim().isNotEmpty) {
      selected.add(existing.toString());
    }
    String? dropdownValue =
        selected.length == 1 && item.values.contains(selected.first)
            ? selected.first
            : null;
    var showAllOptions = false;
    final canCollapseOptions =
        item.multiSelect && type == 'button' && item.values.length > 5;

    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final visibleOptions = canCollapseOptions && !showAllOptions
                ? item.values.take(5).toList()
                : item.values;
            final keyboardInset = MediaQuery.viewInsetsOf(sheetContext).bottom;
            final availableHeight =
                MediaQuery.sizeOf(sheetContext).height - keyboardInset;
            return AnimatedPadding(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              padding: EdgeInsets.only(bottom: keyboardInset),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: availableHeight * 0.92),
                child: Material(
                  color: sheetContext.color.secondaryColor,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(24)),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 42,
                        height: 4,
                        margin: const EdgeInsets.only(top: 10, bottom: 8),
                        decoration: BoxDecoration(
                          color: sheetContext.color.borderColor,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 12, 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    fieldName,
                                    style: TextStyle(
                                      color:
                                          sheetContext.color.textDefaultColor,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    item.multiSelect
                                        ? 'Choose one or more options'
                                        : 'Choose an option',
                                    style: TextStyle(
                                      color: sheetContext.color.textLightColor,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.pop(sheetContext),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                      ),
                      Divider(height: 1, color: sheetContext.color.borderColor),
                      Flexible(
                        fit: FlexFit.loose,
                        child: SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                          child: isInput
                              ? TextField(
                                  controller: inputController,
                                  autofocus: true,
                                  keyboardType: type == 'number'
                                      ? const TextInputType.numberWithOptions(
                                          decimal: true)
                                      : TextInputType.text,
                                  decoration: InputDecoration(
                                    hintText:
                                        item.placeholder ?? 'Enter $fieldName',
                                    prefixIcon: Icon(
                                      type == 'number'
                                          ? Icons.numbers_rounded
                                          : Icons.edit_outlined,
                                    ),
                                    filled: true,
                                    fillColor:
                                        sheetContext.color.backgroundColor,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      borderSide: BorderSide(
                                        color: sheetContext.color.borderColor,
                                      ),
                                    ),
                                  ),
                                )
                              : type == 'dropdown'
                                  ? DropdownButtonFormField<String>(
                                      initialValue: dropdownValue,
                                      isExpanded: true,
                                      menuMaxHeight: availableHeight * 0.55,
                                      decoration: InputDecoration(
                                        hintText: item.placeholder ??
                                            'Select $fieldName',
                                        filled: true,
                                        fillColor:
                                            sheetContext.color.backgroundColor,
                                        border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                      ),
                                      items: item.values
                                          .map((option) => DropdownMenuItem(
                                                value: option,
                                                child: Text(
                                                  option,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ))
                                          .toList(),
                                      onChanged: (value) => setSheetState(() {
                                        dropdownValue = value;
                                        selected
                                          ..clear()
                                          ..addAll(value == null
                                              ? const <String>[]
                                              : <String>[value]);
                                      }),
                                    )
                                  : Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          spacing: 10,
                                          runSpacing: 10,
                                          children:
                                              visibleOptions.map((option) {
                                            final isSelected =
                                                selected.contains(option);
                                            return FilterChip(
                                              label: Text(option),
                                              selected: isSelected,
                                              showCheckmark: true,
                                              selectedColor: sheetContext
                                                  .color.territoryColor
                                                  .withValues(alpha: 0.12),
                                              side: BorderSide(
                                                color: isSelected
                                                    ? sheetContext
                                                        .color.territoryColor
                                                    : sheetContext
                                                        .color.borderColor,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                              onSelected: (_) {
                                                setSheetState(() {
                                                  if (item.multiSelect) {
                                                    isSelected
                                                        ? selected
                                                            .remove(option)
                                                        : selected.add(option);
                                                  } else {
                                                    selected
                                                      ..clear()
                                                      ..add(option);
                                                  }
                                                });
                                              },
                                            );
                                          }).toList(),
                                        ),
                                        if (canCollapseOptions) ...[
                                          const SizedBox(height: 8),
                                          TextButton.icon(
                                            onPressed: () => setSheetState(
                                              () => showAllOptions =
                                                  !showAllOptions,
                                            ),
                                            icon: Icon(
                                              showAllOptions
                                                  ? Icons
                                                      .keyboard_arrow_up_rounded
                                                  : Icons
                                                      .keyboard_arrow_down_rounded,
                                            ),
                                            label: Text(
                                              showAllOptions
                                                  ? 'Show less'
                                                  : 'Show more (${item.values.length - 5})',
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(
                              color: sheetContext.color.borderColor,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => Navigator.pop(
                                  sheetContext,
                                  <String, dynamic>{
                                    'apply': true,
                                    'value': null,
                                  },
                                ),
                                child: const Text('Clear'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: ElevatedButton(
                                onPressed: () {
                                  final dynamic value = isInput
                                      ? (inputController.text.trim().isEmpty
                                          ? null
                                          : inputController.text.trim())
                                      : type == 'dropdown'
                                          ? dropdownValue
                                          : item.multiSelect
                                              ? selected.toList()
                                              : (selected.isEmpty
                                                  ? null
                                                  : selected.first);
                                  Navigator.pop(
                                    sheetContext,
                                    <String, dynamic>{
                                      'apply': true,
                                      'value': value,
                                    },
                                  );
                                },
                                child: const Text('Apply'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    inputController.dispose();
    if (!mounted || result?['apply'] != true) return;
    setState(() {
      _setDynamicCustomFilterValue(fieldName, result?['value']);
    });
    _fetchFilteredItems();
  }

  void _fetchFilteredItems() {
    final categoryId = _activeCategoryId;
    context.read<FetchItemFromCategoryCubit>().fetchItemFromCategory(
          categoryId: categoryId,
          search: searchController.text,
          sortBy: sortBy,
          filter: filter,
        );
  }

  Future<void> _loadPropertyFilterConfiguration(String slug) async {
    final requestedSlug = slug.trim();
    if (requestedSlug.isEmpty) return;
    try {
      final configuration = await FilterRepository().getFilters(requestedSlug);
      if (!mounted) return;
      setState(() {
        _propertyFilterConfiguration = configuration;
        filter = (filter ??
                ItemFilterModel(categoryId: _activeCategoryId.toString()))
            .copyWith(categorySlug: configuration.slug ?? requestedSlug);
        Constant.itemFilter = filter;
        _syncQuickFilterLabelsFromFilter();
      });
    } catch (_) {
      // The full filter screen remains available if the quick-filter metadata
      // cannot be refreshed.
    }
  }

  bool _isMeaningfulFilterValue(dynamic value) {
    if (value == null) return false;
    if (value is Iterable) return value.isNotEmpty;
    return value.toString().trim().isNotEmpty;
  }

  int get _activeFiltersCount {
    var count = 0;
    if ((filter?.minPrice?.isNotEmpty ?? false) ||
        (filter?.maxPrice?.isNotEmpty ?? false)) {
      count++;
    }
    if (filter?.postedSince?.isNotEmpty ?? false) count++;
    if ((filter?.city?.isNotEmpty ?? false) &&
        filter!.city != (HiveUtils.getCityName() ?? '')) {
      count++;
    }
    final uniqueNames = <String>{};
    filter?.customFields?.forEach((key, value) {
      if (_isMeaningfulFilterValue(value)) {
        uniqueNames.add(_normalizeFilterName(key));
      }
    });
    return count + uniqueNames.length;
  }

  void _launchCall(String? phone) async {
    final sanitized = PhoneNumberHelper.sanitizeDialNumber(phone);
    if (sanitized == null) {
      HelperUtils.showSnackBarMessage(context, "Phone number not available");
      return;
    }
    final url = Uri(scheme: 'tel', path: sanitized);
    if (await canLaunchUrl(url)) {
      await launchUrl(url);
    } else {
      HelperUtils.showSnackBarMessage(context, "Could not launch phone call");
    }
  }

  void _launchWhatsApp(ItemModel item) async {
    final phone = item.sellerPhone;
    if (!item.hasVisiblePhoneNumber || phone == null) return;

    final cleanPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final message = Uri.encodeComponent(
      "Hi, I am interested in your ad '${item.name ?? ''}' on ${Constant.appName}.",
    );
    final url = Uri.parse('https://wa.me/$cleanPhone?text=$message');
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      HelperUtils.showSnackBarMessage(context, 'Could not open WhatsApp');
    }
  }

  void _openChat(BuildContext context, ItemModel item) {
    UiUtils.checkUser(
      onNotGuest: () {
        Navigator.push(
          context,
          BlurredRouter(
            builder: (context) {
              return MultiBlocProvider(
                providers: [
                  BlocProvider(
                    create: (context) => LoadChatMessagesCubit(),
                  ),
                  BlocProvider(
                    create: (context) => DeleteMessageCubit(),
                  ),
                ],
                child: Builder(builder: (context) {
                  return ChatScreen(
                    profilePicture: item.user?.profile ?? "",
                    itemTitle: item.name ?? "",
                    userId: item.user?.id?.toString() ??
                        item.userId?.toString() ??
                        "",
                    itemImage: item.image ?? "",
                    userName: item.user?.name ?? "",
                    itemId: item.id?.toString() ?? "",
                    date: item.created ?? "",
                    from: "item",
                    itemOfferId: 0,
                    itemPrice: item.price ?? 0.0,
                    itemOfferPrice: null,
                    status: item.status,
                    buyerId: HiveUtils.getUserId(),
                    alreadyReview: false,
                    isPurchased: item.isPurchased ?? 0,
                  );
                }),
              );
            },
          ),
        );
      },
      context: context,
    );
  }

  Widget _favButton(BuildContext context, ItemModel item) {
    if (item.id == null) return const SizedBox.shrink();
    bool isLike = context.read<FavoriteCubit>().isItemFavorite(item.id!);

    return BlocProvider(
      create: (context) => UpdateFavoriteCubit(FavoriteRepository()),
      child: BlocConsumer<FavoriteCubit, FavoriteState>(
        bloc: context.read<FavoriteCubit>(),
        listener: ((context, state) {
          if (state is FavoriteFetchSuccess) {
            isLike = context.read<FavoriteCubit>().isItemFavorite(item.id!);
          }
        }),
        builder: (context, likeAndDislikeState) {
          return BlocConsumer<UpdateFavoriteCubit, UpdateFavoriteState>(
            bloc: context.read<UpdateFavoriteCubit>(),
            listener: ((context, state) {
              if (state is UpdateFavoriteSuccess) {
                if (state.wasProcess) {
                  context.read<FavoriteCubit>().addFavoriteitem(state.item);
                } else {
                  context.read<FavoriteCubit>().removeFavoriteItem(state.item);
                }
              }
            }),
            builder: (context, state) {
              return InkWell(
                onTap: () {
                  UiUtils.checkUser(
                    onNotGuest: () {
                      if (isLike) {
                        context.read<UpdateFavoriteCubit>().setFavoriteItem(
                              item: item,
                              type: 0,
                            );
                        return;
                      }
                      context.read<UpdateFavoriteCubit>().setFavoriteItem(
                            item: item,
                            type: 1,
                          );
                      SaveToFavoriteBottomSheet.show(context, item: item);
                    },
                    context: context,
                  );
                },
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.9),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 4,
                      ),
                    ],
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: state is UpdateFavoriteInProgress
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            isLike ? Icons.favorite : Icons.favorite_border_rounded,
                            size: 19,
                            color: isLike ? Colors.red : const Color(0xFF64748B),
                          ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _chipFilterCubit = FetchSubCategoriesCubit();
    // Initialize chain from arguments or empty
    _currentChain = widget.selectedCategoryChain != null
        ? List.from(widget.selectedCategoryChain!)
        : [];
    if (_currentChain.isEmpty && widget.categoryId.isNotEmpty) {
      _currentChain.add(CategoryModel(
          id: int.tryParse(widget.categoryId) ?? 0,
          name: widget.categoryName,
          slug: widget.categorySlug,
          children: [],
          subcategoriesCount: 0));
    }

    _currentCategoryIds =
        widget.categoryIds != null ? List.from(widget.categoryIds!) : [];
    _propertyFilterConfiguration = widget.filterConfiguration;
    searchbody = {};
    filter = widget.appliedFilter;
    searchController = TextEditingController(text: widget.initialSearch ?? '');
    previousSearchQuery = widget.initialSearch?.trim() ?? '';
    searchController.addListener(searchItemListener);
    controller = ScrollController()..addListener(_loadMore);

    ItemFilterModel initialFilter = filter != null
        ? filter!.copyWith(
            country:
                (filter!.country != null && filter!.country!.trim().isNotEmpty)
                    ? filter!.country
                    : (HiveUtils.getCountryName() ?? ""),
            state: (filter!.state != null && filter!.state!.trim().isNotEmpty)
                ? filter!.state
                : (HiveUtils.getStateName() ?? ""),
            city: (filter!.city != null && filter!.city!.trim().isNotEmpty)
                ? filter!.city
                : (HiveUtils.getCityName() ?? ""),
            areaId: filter!.areaId ??
                (HiveUtils.getAreaId() != null
                    ? int.tryParse(HiveUtils.getAreaId().toString())
                    : null),
            radius: filter!.radius ?? HiveUtils.getNearbyRadius(),
            latitude: filter!.latitude ?? HiveUtils.getLatitude(),
            longitude: filter!.longitude ?? HiveUtils.getLongitude(),
          )
        : ItemFilterModel(
            country: HiveUtils.getCountryName() ?? "",
            areaId: HiveUtils.getAreaId() != null
                ? int.tryParse(HiveUtils.getAreaId().toString())
                : null,
            city: HiveUtils.getCityName() ?? "",
            state: HiveUtils.getStateName() ?? "",
            categoryId: widget.categoryId,
            radius: HiveUtils.getNearbyRadius(),
            latitude: HiveUtils.getLatitude(),
            longitude: HiveUtils.getLongitude(),
          );

    if ((initialFilter.categorySlug?.trim().isEmpty ?? true) &&
        (widget.categorySlug?.trim().isNotEmpty ?? false)) {
      initialFilter = initialFilter.copyWith(categorySlug: widget.categorySlug);
    }
    filter = initialFilter;
    Constant.itemFilter = initialFilter;

    final catIdLower = widget.categoryId;
    final catNameLower = widget.categoryName.toLowerCase();
    final catSlugLower = (filter?.categorySlug ??
            _propertyFilterConfiguration?.slug ??
            (_currentChain.isNotEmpty ? _currentChain.last.slug : null) ??
            '')
        .toLowerCase();
    if (catIdLower == '143' ||
        catNameLower.contains('off-plan') ||
        catNameLower.contains('off plan') ||
        catSlugLower.contains('off-plan') ||
        catSlugLower.contains('new-project')) {
      _selectedRentSaleLabel = "Off-Plan";
    } else if (catIdLower == '139' ||
        catNameLower.contains('sale') ||
        catNameLower.contains('buy') ||
        catSlugLower.contains('property-for-sale')) {
      _selectedRentSaleLabel = "Buy";
    } else if (catIdLower == '68' || catNameLower.contains('room')) {
      _selectedRentSaleLabel = "Rent";
    } else {
      _selectedRentSaleLabel = "Rent";
    }

    _syncQuickFilterLabelsFromFilter();
    if (_propertyFilterConfiguration == null) {
      final configurationSlug = _activeCategorySlug;
      if (configurationSlug.isNotEmpty) {
        _loadPropertyFilterConfiguration(configurationSlug);
      }
    }

    if (HiveUtils.isUserAuthenticated()) {
      context.read<FetchSavedSearchesCubit>().fetchSavedSearches();
    }

    final catIdInt = _activeCategoryId;
    context.read<FetchItemFromCategoryCubit>().fetchItemFromCategory(
        categoryId: catIdInt,
        search: widget.initialSearch?.trim() ?? '',
        filter: initialFilter);

    Future.delayed(Duration.zero, () {
      selectedcategoryId = widget.categoryId;
      selectedcategoryName = widget.categoryName;
      searchbody[Api.categoryId] = widget.categoryId;
      setState(() {});
    });
  }

  @override
  void dispose() {
    controller.removeListener(_loadMore);
    controller.dispose();
    searchController.dispose();
    _chipFilterCubit.close();
    super.dispose();
  }

  //this will listen and manage search
  void searchItemListener() {
    _searchDelay?.cancel();
    searchCallAfterDelay();
  }

//This will create delay so we don't face rapid api call
  void searchCallAfterDelay() {
    _searchDelay = Timer(const Duration(milliseconds: 500), itemSearch);
  }

  ///This will call api after some delay
  void itemSearch() {
    // if (searchController.text.isNotEmpty) {
    if (previousSearchQuery != searchController.text) {
      _fetchFilteredItems();
      previousSearchQuery = searchController.text;
      setState(() {});
    }
  }

  void _loadMore() async {
    if (controller.isEndReached()) {
      if (context.read<FetchItemFromCategoryCubit>().hasMoreData()) {
        context.read<FetchItemFromCategoryCubit>().fetchItemFromCategoryMore(
            catId: _activeCategoryId,
            search: searchController.text,
            sortBy: sortBy,
            filter: filter);
      }
    }
  }

  Widget _buildLocationHeader() {
    return Container(
      color: context.color.backgroundColor,
      padding: const EdgeInsets.fromLTRB(8, 4, 16, 4),
      child: Row(
        children: [
          IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 20,
              color: context.color.textDefaultColor,
            ),
            onPressed: () => Navigator.pop(context),
          ),
          Expanded(
            child: Container(
              height: 42,
              decoration: BoxDecoration(
                border: Border.all(
                  width: 1,
                  color: const Color(0xFFE2E8F0),
                ),
                borderRadius: BorderRadius.circular(12),
                color: const Color(0xFFF1F5F9),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 10),
                  Icon(
                    _isJobsVertical()
                        ? Icons.search_rounded
                        : (_isPropertyVertical()
                            ? Icons.search_rounded
                            : Icons.search_rounded),
                    size: 20,
                    color: context.color.textDefaultColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: searchController,
                      style: TextStyle(
                        color: context.color.textDefaultColor,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        isDense: true,
                        hintText: _isJobsVertical()
                            ? "Search job title, role or keywords..."
                            : (_isPropertyVertical()
                                ? "Enter Neighborhood or Building"
                                : "Search in ${widget.categoryName.isNotEmpty ? widget.categoryName : 'Items'}..."),
                        hintStyle: TextStyle(
                          color: context.color.textLightColor,
                          fontSize: 13,
                        ),
                      ),
                      onEditingComplete: () {
                        FocusScope.of(context).unfocus();
                      },
                    ),
                  ),
                  if (searchController.text.isNotEmpty)
                    IconButton(
                      icon: Icon(
                        Icons.close,
                        size: 16,
                        color: context.color.textLightColor,
                      ),
                      onPressed: () {
                        searchController.clear();
                        setState(() {});
                        final catIdInt = _activeCategoryId;
                        context
                            .read<FetchItemFromCategoryCubit>()
                            .fetchItemFromCategory(
                              categoryId: catIdInt,
                              search: "",
                              filter: filter,
                            );
                      },
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubHeader() {
    final cityName = HiveUtils.getCityName() ?? "Dushanbe";
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          InkWell(
            onTap: () {
              Navigator.pushNamed(context, Routes.citiesScreen)
                  .then((value) {
                setState(() {});
                _fetchFilteredItems();
              });
            },
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.location_on,
                    size: 18,
                    color: Color(0xFF007AFF),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    cityName,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: context.color.textDefaultColor,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: context.color.textDefaultColor,
                  ),
                ],
              ),
            ),
          ),
          InkWell(
            onTap: _openFullFilterScreen,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    Icons.tune_rounded,
                    size: 22,
                    color: context.color.textDefaultColor,
                  ),
                  if (_activeFiltersCount > 0)
                    Positioned(
                      top: -2,
                      right: -2,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Color(0xFF007AFF),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String? _selectedSegmentValue;
  String? _detectedFilterFieldName;

  List<String> _extractDynamicSegments(List<ItemModel> items) {
    if (_isPropertyVertical()) {
      final furnishingFilter = _propertyFilterByNames(
        const ['Is it furnished?', 'Furnishing', 'Furnished'],
      );
      if (furnishingFilter == null) return const [];
      _detectedFilterFieldName = furnishingFilter.name;
      return furnishingFilter.values;
    }

    if (items.isEmpty) return [];

    Map<String, Set<String>> fieldValues = {};

    for (var item in items) {
      if (item.customFields == null) continue;
      for (var cf in item.customFields!) {
        final fieldName = (cf.name ?? "").trim();
        if (fieldName.isEmpty) continue;

        dynamic rawVal = cf.value;
        String val = "";
        if (rawVal is List && rawVal.isNotEmpty) {
          val = rawVal.first?.toString() ?? "";
        } else if (rawVal != null) {
          val = rawVal.toString();
        }
        val = val.trim();
        // Exclude purely numeric ID values (e.g. "65", "64")
        if (val.isNotEmpty && val.length < 25 && int.tryParse(val) == null) {
          fieldValues.putIfAbsent(fieldName, () => {}).add(val);
        }
      }
    }

    final priorityKeys = _isJobsVertical()
        ? [
            "job type",
            "employment type",
            "career level",
            "gender",
            "qualification",
            "experience",
          ]
        : [
            "furnished",
            "transmission",
            "condition",
            "fuel type",
            "fuel",
            "body type",
            "property type",
            "type",
          ];

    for (var key in priorityKeys) {
      for (var entry in fieldValues.entries) {
        if (entry.key.toLowerCase().contains(key) &&
            entry.value.length >= 2 &&
            entry.value.length <= 6) {
          _detectedFilterFieldName = entry.key;
          return entry.value.toList();
        }
      }
    }

    for (var entry in fieldValues.entries) {
      if (entry.value.length >= 2 && entry.value.length <= 5) {
        _detectedFilterFieldName = entry.key;
        return entry.value.toList();
      }
    }

    return [];
  }

  // Widget _buildDynamicSegmentTabs(List<ItemModel> items) {
  //   final segmentOptions = _extractDynamicSegments(items);
  //   if (segmentOptions.isEmpty) {
  //     return const SizedBox.shrink();
  //   }

  //   List<String> allTabs = ["All", ...segmentOptions];

  //   return Container(
  //     color: context.color.backgroundColor,
  //     padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
  //     child: SingleChildScrollView(
  //       scrollDirection: Axis.horizontal,
  //       child: Row(
  //         children: allTabs.map((tabTitle) {
  //           final isSelected =
  //               (tabTitle == "All" && _selectedSegmentValue == null) ||
  //                   (_selectedSegmentValue != null &&
  //                       _selectedSegmentValue!.toLowerCase() ==
  //                           tabTitle.toLowerCase());

  //           return Padding(
  //             padding: const EdgeInsets.only(right: 8),
  //             child: InkWell(
  //               borderRadius: BorderRadius.circular(8),
  //               onTap: () {
  //                 setState(() {
  //                   if (tabTitle == "All") {
  //                     _selectedSegmentValue = null;
  //                     if (_isPropertyVertical()) {
  //                       _setCustomFilterValue(
  //                         _detectedFilterFieldName ?? 'Is it furnished?',
  //                         null,
  //                       );
  //                     }
  //                   } else {
  //                     _selectedSegmentValue = tabTitle;
  //                     if (_isPropertyVertical()) {
  //                       _setCustomFilterValue(
  //                         _detectedFilterFieldName ?? 'Is it furnished?',
  //                         tabTitle.toLowerCase(),
  //                       );
  //                     }
  //                   }
  //                 });

  //                 if (_isPropertyVertical()) {
  //                   _fetchFilteredItems();
  //                 }
  //               },
  //               child: Container(
  //                 height: 36,
  //                 padding: const EdgeInsets.symmetric(horizontal: 16),
  //                 decoration: BoxDecoration(
  //                   color: isSelected
  //                       ? const Color(0xFFE8F1FD)
  //                       : const Color(0xFFF1F5F9),
  //                   borderRadius: BorderRadius.circular(8),
  //                   border: Border.all(
  //                     color: isSelected
  //                         ? const Color(0xFF2979FF).withValues(alpha: 0.6)
  //                         : context.color.borderColor.withValues(alpha: 0.6),
  //                     width: 1,
  //                   ),
  //                 ),
  //                 child: Center(
  //                   child: Text(
  //                     tabTitle,
  //                     style: TextStyle(
  //                       color: isSelected
  //                           ? const Color(0xFF1565C0)
  //                           : context.color.textDefaultColor,
  //                       fontSize: 13,
  //                       fontWeight:
  //                           isSelected ? FontWeight.bold : FontWeight.w500,
  //                     ),
  //                   ),
  //                 ),
  //               ),
  //             ),
  //           );
  //         }).toList(),
  //       ),
  //     ),
  //   );
  // }

  void _syncQuickFilterLabelsFromFilter() {
    if (filter == null) return;
    _selectedPropertyTypeLabel = 'Property Type';
    _selectedRoomsLabel = 'Bedrooms';
    _selectedBathroomsLabel = 'Bathrooms';
    _selectedSegmentValue = null;
    if (filter!.categorySlug != null) {
      final s = filter!.categorySlug!.toLowerCase();
      if (s.contains('off-plan') ||
          s.contains('off_plan') ||
          s.contains('offplan')) {
        _selectedRentSaleLabel = "Off-Plan";
      } else if (s.contains('sale') || s.contains('buy')) {
        _selectedRentSaleLabel = "Buy";
      } else if (s.contains('rent')) {
        _selectedRentSaleLabel = "Rent";
      }
    }
    if ((filter!.minPrice != null && filter!.minPrice!.isNotEmpty) ||
        (filter!.maxPrice != null && filter!.maxPrice!.isNotEmpty)) {
      final minP = filter!.minPrice ?? "";
      final maxP = filter!.maxPrice ?? "";
      if (minP.isNotEmpty && maxP.isNotEmpty) {
        _selectedPriceRangeLabel = "$minP - $maxP";
      } else if (minP.isNotEmpty) {
        _selectedPriceRangeLabel = "> $minP";
      } else if (maxP.isNotEmpty) {
        _selectedPriceRangeLabel = "< $maxP";
      }
    } else {
      _selectedPriceRangeLabel = "Price Range";
    }

    final configuration = _propertyFilterConfiguration;
    if (configuration != null) {
      FilterSubCategory? selectedCategory;
      for (final category in configuration.children) {
        if (category.id?.toString() == filter!.categoryId ||
            (category.slug != null && category.slug == filter!.categorySlug)) {
          selectedCategory = category;
          break;
        }
      }
      final selectedName = selectedCategory?.name?.trim() ?? '';
      if (selectedName.isNotEmpty &&
          !selectedName.toLowerCase().startsWith('all')) {
        _selectedPropertyTypeLabel = selectedName;
      } else if (configuration.slug == filter!.categorySlug &&
          !const {65, 139, 143}.contains(configuration.id)) {
        final configurationName = configuration.name?.trim() ?? '';
        if (configurationName.isNotEmpty &&
            !configurationName.toLowerCase().startsWith('all')) {
          _selectedPropertyTypeLabel = configurationName;
        }
      }
    }

    final bedroomsFilter =
        _propertyFilterByNames(const ['Bedrooms', 'Bedroom']);
    final bedroomValue =
        _singleCustomFilterValue(bedroomsFilter?.name ?? 'Bedrooms');
    if (bedroomValue != null) {
      _selectedRoomsLabel = '$bedroomValue Bedrooms';
    }

    final bathroomsFilter =
        _propertyFilterByNames(const ['Bathrooms', 'Bathroom']);
    final bathroomValue =
        _singleCustomFilterValue(bathroomsFilter?.name ?? 'Bathrooms');
    if (bathroomValue != null) {
      _selectedBathroomsLabel = '$bathroomValue Bathrooms';
    }

    final furnishingFilter = _propertyFilterByNames(
      const ['Is it furnished?', 'Furnishing', 'Furnished'],
    );
    final furnishingValue = _singleCustomFilterValue(
      furnishingFilter?.name ?? 'Is it furnished?',
    );
    if (furnishingValue != null) {
      _selectedSegmentValue = furnishingValue.toLowerCase().contains('un')
          ? 'Unfurnished'
          : 'Furnished';
    }
  }

  void _openFullFilterScreen() {
    final catIdInt = _activeCategoryId;
    CategoryModel? activeCategory;
    if (_currentChain.isNotEmpty) {
      activeCategory = _currentChain.last;
    } else if (widget.selectedCategoryChain != null &&
        widget.selectedCategoryChain!.isNotEmpty) {
      activeCategory = widget.selectedCategoryChain!.first;
    } else {
      activeCategory = CategoryModel(
        id: catIdInt,
        name: widget.categoryName,
        slug: _activeCategorySlug,
        children: [],
        subcategoriesCount: 0,
      );
    }

    if (_activeCategorySlug.isNotEmpty ||
        _propertyFilterConfiguration != null) {
      Navigator.pushNamed(
        context,
        Routes.filterpage,
        arguments: {
          'category': activeCategory,
          'categorySlug': _activeCategorySlug,
          'isFromItemsList': true,
          'filterConfiguration': _propertyFilterConfiguration,
        },
      ).then((result) {
        if (result != null && result is Map) {
          final catIdStr = result['catID']?.toString();
          if (result['appliedFilter'] is ItemFilterModel) {
            filter = result['appliedFilter'] as ItemFilterModel;
            Constant.itemFilter = filter;
          }
          if (result['filterConfiguration'] is FilterCategory) {
            _propertyFilterConfiguration =
                result['filterConfiguration'] as FilterCategory;
          }
          if (catIdStr != null && catIdStr.isNotEmpty) {
            _currentCategoryIds = result['categoryIds'] != null
                ? List<String>.from(result['categoryIds'])
                : _currentCategoryIds;
            if (result['selectedCategoryChain'] != null) {
              _currentChain =
                  List<CategoryModel>.from(result['selectedCategoryChain']);
            }
            final newCatIdInt = int.tryParse(catIdStr) ?? 0;
            if (newCatIdInt != 0) {
              _fetchFilteredItems();
            }
            _syncQuickFilterLabelsFromFilter();
            setState(() {});
          }
        }
      });
    } else {
      Navigator.pushNamed(
        context,
        Routes.filterScreen,
        arguments: {
          "update": getFilterValue,
          "from": "itemsList",
          "categoryIds": _currentCategoryIds,
          "categoryList": _currentChain,
        },
      ).then((value) {
        if (value == true && filter != null) {
          ItemFilterModel updatedFilter =
              filter!.copyWith(categoryId: widget.categoryId);
          context.read<FetchItemFromCategoryCubit>().fetchItemFromCategory(
                categoryId: catIdInt,
                search: searchController.text,
                filter: updatedFilter,
              );
          setState(() {});
        }
      });
    }
  }

  Widget _buildFilterChips() {
    final activeFiltersCount = _activeFiltersCount;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          // "All" chip matching listing_electronics.jpeg
          InkWell(
            onTap: () {
              if (activeFiltersCount > 0) {
                filter = null;
                Constant.itemFilter = null;
                // custom filter values cleared with filter reset above
                _fetchFilteredItems();
                setState(() {});
              }
            },
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              decoration: BoxDecoration(
                color: activeFiltersCount == 0
                    ? const Color(0xFF007AFF)
                    : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: activeFiltersCount == 0
                      ? const Color(0xFF007AFF)
                      : const Color(0xFFE2E8F0),
                ),
              ),
              child: Text(
                "All",
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: activeFiltersCount == 0
                      ? Colors.white
                      : context.color.textDefaultColor,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Filter count chip -> opens full filter screen
          ActionChip(
            avatar: Icon(
              Icons.tune_rounded,
              size: 16,
              color: activeFiltersCount > 0
                  ? Colors.white
                  : context.color.textDefaultColor,
            ),
            label: Text(
              activeFiltersCount > 0
                  ? "Filters ($activeFiltersCount)"
                  : "Filters",
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: activeFiltersCount > 0
                    ? Colors.white
                    : context.color.textDefaultColor,
              ),
            ),
            backgroundColor: activeFiltersCount > 0
                ? context.color.territoryColor
                : const Color(0xFFF1F5F9),
            side: BorderSide(
              color: activeFiltersCount > 0
                  ? context.color.territoryColor
                  : const Color(0xFFE2E8F0),
            ),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            onPressed: _openFullFilterScreen,
          ),
          const SizedBox(width: 8),

          for (final apiFilter in _apiQuickFilters) ...[
            _buildQuickFilterPill(
              label: _apiFilterLabel(apiFilter),
              isActive:
                  _isMeaningfulFilterValue(_customFilterValue(apiFilter.name!)),
              onTap: () => _showApiQuickFilter(apiFilter),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  Widget _buildQuickFilterPill({
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isActive
              ? context.color.territoryColor.withValues(alpha: 0.12)
              : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isActive
                ? context.color.territoryColor
                : const Color(0xFFE2E8F0),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                color: isActive
                    ? context.color.territoryColor
                    : context.color.textDefaultColor,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: isActive
                  ? context.color.territoryColor
                  : context.color.textLightColor,
            ),
          ],
        ),
      ),
    );
  }

  bool _isAllFieldsSelected = false;

  void _restoreSelection(int chainIndex) {
    setState(() {
      _isAllFieldsSelected = false;

      // Truncate chain after chainIndex
      if (_currentChain.length > chainIndex + 1) {
        _currentChain.removeRange(chainIndex + 1, _currentChain.length);
      }

      List<String> newIds = [];
      if (widget.categoryIds != null &&
          widget.categoryIds!.isNotEmpty &&
          widget.categoryIds!.length > 1) {
        newIds.add(widget.categoryIds![0]);
      }
      for (var cat in _currentChain) {
        if (cat.id != null && !newIds.contains(cat.id.toString())) {
          newIds.add(cat.id.toString());
        }
      }
      _currentCategoryIds = newIds;

      // Fetch
      CategoryModel? targetCat =
          _currentChain.isNotEmpty ? _currentChain.last : null;
      int targetId = targetCat?.id ?? int.tryParse(widget.categoryId) ?? 0;

      context.read<FetchItemFromCategoryCubit>().fetchItemFromCategory(
          categoryId: targetId, search: searchController.text, filter: filter);
    });
  }

  CategoryModel? _findCategoryInTree(
      List<CategoryModel> categories, int targetId) {
    for (var cat in categories) {
      if (cat.id == targetId) return cat;
      if (cat.children != null && cat.children!.isNotEmpty) {
        final found = _findCategoryInTree(cat.children!, targetId);
        if (found != null) return found;
      }
    }
    return null;
  }

  void _showDynamicFilterBottomSheet(int chainIndex) {
    int parentId = 0;
    if (chainIndex == 0) {
      if (widget.categoryIds != null && widget.categoryIds!.length > 1) {
        parentId = int.tryParse(widget.categoryIds![0]) ?? 0;
      } else if (_currentChain.isNotEmpty) {
        parentId = _currentChain[0].id ?? int.tryParse(widget.categoryId) ?? 0;
      } else {
        parentId = int.tryParse(widget.categoryId) ?? 0;
      }
    } else {
      if (chainIndex - 1 < _currentChain.length) {
        parentId = _currentChain[chainIndex - 1].id ?? 0;
      }
    }

    if (parentId != 0) {
      _chipFilterCubit.fetchSubCategories(categoryId: parentId);
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        CategoryModel? selectedCategory;
        if (_currentChain.length > chainIndex) {
          selectedCategory = _currentChain[chainIndex];
        }

        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
            return DraggableScrollableSheet(
              initialChildSize: 0.65,
              minChildSize: 0.4,
              maxChildSize: 0.9,
              expand: false,
              builder: (context, scrollController) {
                return Material(
                  color: const Color(0xFFF1F5F9),
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(20)),
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: Column(
                      children: [
                        // Drag Handle
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: BoxDecoration(
                              color: context.color.borderColor,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text("Select Category",
                                style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: context.color.textDefaultColor)),
                            GestureDetector(
                              onTap: () => Navigator.pop(context),
                              child: Icon(Icons.close,
                                  color: context.color.textDefaultColor),
                            )
                          ],
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: BlocProvider.value(
                            value: _chipFilterCubit,
                            child: BlocBuilder<FetchSubCategoriesCubit,
                                FetchSubCategoriesState>(
                              builder: (context, state) {
                                if (state is FetchSubCategoriesInProgress) {
                                  return const Center(
                                      child: CircularProgressIndicator());
                                }
                                if (state is FetchSubCategoriesSuccess) {
                                  List<CategoryModel> displayCategories = [];
                                  bool isMainCategory = false;

                                  if (parentId != 0) {
                                    final parentModel = _findCategoryInTree(
                                        state.categories, parentId);
                                    if (parentModel != null &&
                                        parentModel.children != null &&
                                        parentModel.children!.isNotEmpty) {
                                      displayCategories = parentModel.children!;
                                      isMainCategory = false;
                                    } else {
                                      displayCategories = state.categories;
                                      isMainCategory = true;
                                    }
                                  } else {
                                    displayCategories = state.categories;
                                    isMainCategory = true;
                                  }

                                  if (displayCategories.isEmpty) {
                                    return Center(
                                      child: Text(
                                        "No subcategories available",
                                        style: TextStyle(
                                            color:
                                                context.color.textLightColor),
                                      ),
                                    );
                                  }

                                  if (isMainCategory) {
                                    // Grid View for Main Categories
                                    return GridView.builder(
                                      controller: scrollController,
                                      physics: const BouncingScrollPhysics(),
                                      itemCount: displayCategories.length,
                                      gridDelegate:
                                          const SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: 3,
                                        mainAxisSpacing: 12,
                                        crossAxisSpacing: 12,
                                        childAspectRatio: 0.92,
                                      ),
                                      itemBuilder: (context, index) {
                                        CategoryModel cat =
                                            displayCategories[index];
                                        bool isSelected =
                                            selectedCategory?.id == cat.id;

                                        return Material(
                                          color: isSelected
                                              ? context.color.territoryColor
                                                  .withValues(alpha: 0.1)
                                              : context.color.backgroundColor,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          clipBehavior: Clip.antiAlias,
                                          child: InkWell(
                                            onTap: () {
                                              setModalState(() {
                                                selectedCategory = cat;
                                              });
                                            },
                                            child: Container(
                                              decoration: BoxDecoration(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                border: Border.all(
                                                  color: isSelected
                                                      ? context
                                                          .color.territoryColor
                                                      : context
                                                          .color.borderColor,
                                                  width: isSelected ? 1.5 : 1,
                                                ),
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 4,
                                                      vertical: 8),
                                              child: Column(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Container(
                                                    width: 44,
                                                    height: 44,
                                                    padding:
                                                        const EdgeInsets.all(8),
                                                    decoration: BoxDecoration(
                                                      shape: BoxShape.circle,
                                                      color: isSelected
                                                          ? context.color
                                                              .territoryColor
                                                              .withValues(
                                                                  alpha: 0.15)
                                                          : context.color
                                                              .territoryColor
                                                              .withValues(
                                                                  alpha: 0.06),
                                                    ),
                                                    child: (cat.url != null &&
                                                            cat.url!
                                                                .trim()
                                                                .isNotEmpty)
                                                        ? UiUtils.imageType(
                                                            cat.url!,
                                                            fit: BoxFit.contain,
                                                            color: isSelected
                                                                ? context.color
                                                                    .territoryColor
                                                                : null,
                                                          )
                                                        : Icon(
                                                            Icons
                                                                .category_outlined,
                                                            size: 22,
                                                            color: context.color
                                                                .territoryColor,
                                                          ),
                                                  ),
                                                  const SizedBox(height: 6),
                                                  Text(
                                                    cat.name ?? "",
                                                    textAlign: TextAlign.center,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      color: isSelected
                                                          ? context.color
                                                              .territoryColor
                                                          : context.color
                                                              .textDefaultColor,
                                                      fontWeight: isSelected
                                                          ? FontWeight.bold
                                                          : FontWeight.w500,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    );
                                  }

                                  // List View for Subcategories
                                  return ListView.separated(
                                    controller: scrollController,
                                    physics: const BouncingScrollPhysics(),
                                    itemCount: displayCategories.length,
                                    separatorBuilder: (context, index) =>
                                        const Divider(height: 1),
                                    itemBuilder: (context, index) {
                                      CategoryModel cat =
                                          displayCategories[index];
                                      bool isSelected =
                                          selectedCategory?.id == cat.id;

                                      return Material(
                                        color: isSelected
                                            ? context.color.territoryColor
                                                .withValues(alpha: 0.08)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(12),
                                        clipBehavior: Clip.antiAlias,
                                        child: ListTile(
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                  horizontal: 8, vertical: 4),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          leading: Container(
                                            width: 40,
                                            height: 40,
                                            padding: const EdgeInsets.all(8),
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: isSelected
                                                  ? context.color.territoryColor
                                                      .withValues(alpha: 0.15)
                                                  : context.color.territoryColor
                                                      .withValues(alpha: 0.06),
                                            ),
                                            child: (cat.url != null &&
                                                    cat.url!.trim().isNotEmpty)
                                                ? UiUtils.imageType(
                                                    cat.url!,
                                                    fit: BoxFit.contain,
                                                    color: isSelected
                                                        ? context.color
                                                            .territoryColor
                                                        : null,
                                                  )
                                                : Icon(
                                                    Icons.category_outlined,
                                                    size: 20,
                                                    color: context
                                                        .color.territoryColor,
                                                  ),
                                          ),
                                          title: Text(
                                            cat.name ?? "",
                                            style: TextStyle(
                                              fontSize: 14,
                                              color: isSelected
                                                  ? context.color.territoryColor
                                                  : context
                                                      .color.textDefaultColor,
                                              fontWeight: isSelected
                                                  ? FontWeight.bold
                                                  : FontWeight.w500,
                                            ),
                                          ),
                                          trailing: isSelected
                                              ? Icon(Icons.check_circle_rounded,
                                                  color: context
                                                      .color.territoryColor,
                                                  size: 22)
                                              : Icon(
                                                  Icons.radio_button_unchecked,
                                                  color:
                                                      context.color.borderColor,
                                                  size: 22),
                                          onTap: () {
                                            setModalState(() {
                                              selectedCategory = cat;
                                            });
                                          },
                                        ),
                                      );
                                    },
                                  );
                                }
                                return const SizedBox.shrink();
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        SafeArea(
                          top: false,
                          child: UiUtils.buildButton(context, onPressed: () {
                            if (selectedCategory != null) {
                              Navigator.pop(context);
                              _updateSelection(chainIndex, selectedCategory!);
                            }
                          },
                              buttonTitle: "Show Results",
                              textColor: context.color.secondaryColor,
                              buttonColor: context.color.territoryColor,
                              radius: 10),
                        )
                      ],
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  void _updateSelection(int chainIndex, CategoryModel newSelection) {
    setState(() {
      _isAllFieldsSelected = false;

      // Update the chain at this index
      if (_currentChain.length > chainIndex) {
        _currentChain[chainIndex] = newSelection;
      } else {
        _currentChain.add(newSelection);
      }

      // Truncate any existing children
      if (_currentChain.length > chainIndex + 1) {
        _currentChain.removeRange(chainIndex + 1, _currentChain.length);
      }

      // Re-calculate categoryIds chain
      List<String> newIds = [];
      if (widget.categoryIds != null &&
          widget.categoryIds!.isNotEmpty &&
          widget.categoryIds!.length > 1) {
        newIds.add(widget.categoryIds![0]);
      }
      for (var cat in _currentChain) {
        if (cat.id != null && !newIds.contains(cat.id.toString())) {
          newIds.add(cat.id.toString());
        }
      }
      _currentCategoryIds = newIds;

      int targetId = newSelection.id ?? int.tryParse(widget.categoryId) ?? 0;

      context.read<FetchItemFromCategoryCubit>().fetchItemFromCategory(
            categoryId: targetId,
            search: searchController.text,
            filter: filter,
          );
    });
  }

  Widget _buildChip(
      {required String label,
      required bool isActive,
      bool showDropdown = true,
      VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isActive
              ? context.color.territoryColor.withValues(alpha: 0.12)
              : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
              color: isActive
                  ? context.color.territoryColor
                  : context.color.borderColor.withValues(alpha: 0.7),
              width: isActive ? 1.5 : 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label,
                style: TextStyle(
                    color: isActive
                        ? context.color.territoryColor
                        : context.color.textDefaultColor,
                    fontSize: 13,
                    fontWeight: isActive ? FontWeight.bold : FontWeight.w600)),
            if (showDropdown) ...[
              const SizedBox(width: 4),
              Icon(Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: isActive
                      ? context.color.territoryColor
                      : context.color.textDefaultColor),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildVerifiedToggle() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            "Show Verified Properties First",
            style: TextStyle(
              color: context.color.textDefaultColor,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          CupertinoSwitch(
            value: _showVerifiedOnly,
            activeTrackColor: context.color.territoryColor,
            onChanged: (val) {
              setState(() {
                _showVerifiedOnly = val;
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFloatingBottomBar() {
    final catIdInt = int.tryParse(widget.categoryId);
    final city = HiveUtils.getCityName() ?? "Dushanbe";
    final country = HiveUtils.getCountryName() ?? "Tajikistan";
    final locationStr = "$city, $country";

    String suggestedTitle;
    if (searchController.text.trim().isNotEmpty) {
      suggestedTitle = "${searchController.text.trim()} in $city";
    } else if (widget.categoryName.isNotEmpty) {
      suggestedTitle = "${widget.categoryName} in $city";
    } else {
      suggestedTitle = "Search in $city";
    }

    int? parentCatId;
    String? catSlug;
    if (widget.selectedCategoryChain != null &&
        widget.selectedCategoryChain!.isNotEmpty) {
      parentCatId = widget.selectedCategoryChain!.first.id;
      catSlug = widget.selectedCategoryChain!.last.slug;
    }

    return BlocBuilder<FetchSavedSearchesCubit, FetchSavedSearchesState>(
      builder: (context, savedSearchState) {
        final matchedSearch = context
            .read<FetchSavedSearchesCubit>()
            .findSavedSearch(
              query: searchController.text.trim(),
              categoryId: catIdInt,
              apiSearchUrl: "${Api.getItemApi}?category_id=${catIdInt ?? ''}",
            );
        final bool isAlreadySaved = matchedSearch != null;

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 40),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          decoration: BoxDecoration(
            color: context.color.secondaryColor,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: context.color.borderColor.withValues(alpha: 0.7),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.16),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // 1. Sort Button
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: showSortByBottomSheet,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.swap_vert_rounded,
                        size: 18,
                        color: context.color.textDefaultColor,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        "Sort",
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: context.color.textDefaultColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              Container(
                height: 18,
                width: 1,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                color: context.color.borderColor.withValues(alpha: 0.6),
              ),

              // 2. Save Button
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () {
                  SaveSearchBottomSheet.show(
                    context,
                    isAlreadySaved: isAlreadySaved,
                    savedSearchId: matchedSearch?.id,
                    initialTitle:
                        isAlreadySaved ? matchedSearch.title : suggestedTitle,
                    categoryId: catIdInt,
                    parentCategoryId: parentCatId,
                    categorySlug: catSlug,
                    apiSearchUrl:
                        "${Api.getItemApi}?category_id=${catIdInt ?? ''}",
                    location: locationStr,
                    initialNotification: matchedSearch?.notification ?? true,
                    initialSubscribeEmail:
                        matchedSearch?.subscribeEmail ?? false,
                  );
                },
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isAlreadySaved
                            ? Icons.bookmark_rounded
                            : Icons.bookmark_border_rounded,
                        size: 18,
                        color: isAlreadySaved
                            ? context.color.territoryColor
                            : context.color.textDefaultColor,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        isAlreadySaved ? "Saved" : "Save",
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: isAlreadySaved
                              ? context.color.territoryColor
                              : context.color.textDefaultColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String? _getPricePeriod(ItemModel item) {
    if (item.customFields != null) {
      for (var cf in item.customFields!) {
        final name = (cf.name ?? "").toLowerCase();
        final val = (cf.value?.toString() ?? "").toLowerCase();
        if (name.contains("period") || name.contains("rent type")) {
          return cf.value?.toString();
        }
        if (val == "yearly" ||
            val == "monthly" ||
            val == "daily" ||
            val == "weekly") {
          return cf.value?.toString();
        }
      }
    }
    final catName = widget.categoryName.toLowerCase();
    if (catName.contains("rent") || catName.contains("property")) {
      return "Yearly";
    }
    return null;
  }

  Widget _buildPropertyFeatures(ItemModel item) {
    List<Widget> features = [];

    if (item.customFields != null && item.customFields!.isNotEmpty) {
      for (var field in item.customFields!) {
        final name = (field.name ?? "").toLowerCase();
        if (name.contains("upload your cv") ||
            name.contains("cv") ||
            name.contains("resume") ||
            field.type == "fileinput") {
          continue;
        }
        dynamic rawVal = field.value;
        String val = "";
        if (rawVal is List && rawVal.isNotEmpty) {
          val = rawVal.join(", ");
        } else if (rawVal != null) {
          val = rawVal.toString();
        }
        val = val.trim();
        if (val.isEmpty ||
            (val.startsWith("http") &&
                (val.endsWith(".jpg") ||
                    val.endsWith(".png") ||
                    val.endsWith(".pdf") ||
                    val.endsWith(".docx") ||
                    val.endsWith(".doc")))) {
          continue;
        }

        IconData iconData = Icons.label_outline_rounded;

        if (name.contains("bed") || name.contains("room")) {
          iconData = Icons.bed_outlined;
          if (!val.toLowerCase().contains("bed")) val = "$val bed";
        } else if (name.contains("bath")) {
          iconData = Icons.bathtub_outlined;
          if (!val.toLowerCase().contains("bath")) val = "$val bath";
        } else if (name.contains("sqft") ||
            name.contains("size") ||
            name.contains("area")) {
          iconData = Icons.crop_square_rounded;
          if (!val.toLowerCase().contains("sqft") &&
              !val.toLowerCase().contains("sq")) {
            val = "$val sqft";
          }
        } else if (name.contains("kilometer") ||
            name.contains("km") ||
            name.contains("mileage")) {
          iconData = Icons.speed_rounded;
          if (!val.toLowerCase().contains("km")) val = "$val km";
        } else if (name.contains("year") || name.contains("model")) {
          iconData = Icons.calendar_today_outlined;
        } else if (name.contains("transmission") || name.contains("gear")) {
          iconData = Icons.settings_suggest_outlined;
        } else if (name.contains("fuel")) {
          iconData = Icons.local_gas_station_outlined;
        } else if (name.contains("storage") ||
            name.contains("ram") ||
            name.contains("memory")) {
          iconData = Icons.memory_outlined;
        } else if (name.contains("condition")) {
          iconData = Icons.star_border_rounded;
        } else if (name.contains("furnished")) {
          iconData = Icons.chair_outlined;
        }

        if (features.isNotEmpty) {
          features.add(
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                "•",
                style: TextStyle(
                  color: context.color.textLightColor.withValues(alpha: 0.6),
                  fontSize: 12,
                ),
              ),
            ),
          );
        }

        features.add(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(iconData, size: 15, color: context.color.textDefaultColor),
              const SizedBox(width: 4),
              Text(
                val,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: context.color.textDefaultColor,
                ),
              ),
            ],
          ),
        );

        if (features.length >= 7) break;
      }
    }

    if (features.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: features),
      ),
    );
  }

  bool _isJobItem(ItemModel item) {
    if (item.isJobsCategory) return true;
    if (_isJobsVertical()) return true;
    final allCategoryIds = item.allCategoryIds ?? "${item.categoryId ?? ''}";
    final catIdList = allCategoryIds.split(',').map((e) => e.trim()).toList();
    final catSlug = (item.category?.slug ?? '').toLowerCase();
    final catName = (item.category?.name ?? '').toLowerCase();
    return catIdList.contains('4') ||
        catSlug.contains('job') ||
        catName.contains('job');
  }

  bool _isOwnedByCurrentUser(ItemModel item) {
    final currentUserId = HiveUtils.getUserId()?.trim() ?? '';
    final ownerId = (item.user?.id ?? item.userId)?.toString() ?? '';
    return currentUserId.isNotEmpty && ownerId == currentUserId;
  }

  Future<void> _deactivateOwnedHiringPost(ItemModel item) async {
    final itemId = item.id;
    if (itemId == null || _deactivatingHiringItemIds.contains(itemId)) return;
    setState(() => _deactivatingHiringItemIds.add(itemId));
    try {
      final response = await ItemRepository().changeMyItemStatus(
        itemId: itemId,
        status: 'inactive',
      );
      if (response['error'] == true) {
        throw response['message']?.toString() ?? 'Could not deactivate ad';
      }
      if (!mounted) return;
      item
        ..status = 'inactive'
        ..active = false;
      HelperUtils.showSnackBarMessage(
        context,
        response['message']?.toString() ?? 'Ad deactivated successfully',
        type: MessageType.success,
      );
      _fetchFilteredItems();
    } catch (error) {
      if (mounted) {
        HelperUtils.showSnackBarMessage(
          context,
          error.toString(),
          type: MessageType.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _deactivatingHiringItemIds.remove(itemId));
      }
    }
  }

  String? _getJobCustomField(ItemModel item, List<String> aliases) {
    if (item.customFields == null || item.customFields!.isEmpty) return null;
    for (final alias in aliases) {
      final normalizedAlias =
          alias.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
      for (final field in item.customFields!) {
        final fieldName = (field.name ?? field.label ?? '')
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9]'), '');
        if (fieldName == normalizedAlias ||
            fieldName.contains(normalizedAlias)) {
          if (field.value != null && field.value!.isNotEmpty) {
            final val = field.value!
                .map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .join(', ');
            if (val.isNotEmpty) return val;
          }
        }
      }
    }
    return null;
  }

  String _formatJobDate(String? rawDate) {
    if (rawDate == null || rawDate.trim().isEmpty) return '';
    try {
      final dt = DateTime.tryParse(rawDate)?.toLocal();
      if (dt == null) return rawDate;
      final now = DateTime.now();
      final diff = now.difference(dt);
      if (diff.inMinutes < 60) {
        final mins = diff.inMinutes <= 1 ? 1 : diff.inMinutes;
        return '$mins min${mins > 1 ? "s" : ""} ago';
      } else if (diff.inHours < 24 && now.day == dt.day) {
        final hrs = diff.inHours <= 1 ? 1 : diff.inHours;
        return '$hrs hour${hrs > 1 ? "s" : ""} ago';
      } else if (diff.inDays == 1 ||
          (diff.inHours < 48 && now.day - dt.day == 1)) {
        return 'Yesterday';
      } else {
        return dt.toIso8601String().formatDate(format: 'd MMM, yyyy');
      }
    } catch (_) {
      return rawDate;
    }
  }

  Widget _buildJobCard(BuildContext context, ItemModel item) {
    final hideCompany =
        _getJobCustomField(item, ['hide company name', 'hide company'])
                ?.toLowerCase() ==
            'yes';
    String companyName = 'Confidential';
    if (!hideCompany) {
      final customCompany =
          _getJobCustomField(item, ['company name', 'company', 'employer']);
      if (customCompany != null && customCompany.isNotEmpty) {
        companyName = customCompany;
      } else if (item.user?.name != null &&
          item.user!.name!.trim().isNotEmpty) {
        companyName = item.user!.name!.trim();
      }
    }

    // Salary formatting
    final rawSalary = _getJobCustomField(
        item, ['monthly salary', 'salary', 'compensation', 'package']);
    String salaryText;
    if (rawSalary != null && rawSalary.trim().isNotEmpty) {
      if (rawSalary.toLowerCase().contains('negotiable')) {
        salaryText = 'Negotiable Salary';
      } else if (rawSalary.toLowerCase().contains('aed') ||
          rawSalary.toLowerCase().contains('tjs') ||
          rawSalary.toLowerCase().contains('per month')) {
        salaryText = rawSalary;
      } else {
        salaryText = '${Constant.currencySymbol} $rawSalary per month';
      }
    } else if (item.price != null && item.price! > 0) {
      salaryText =
          '${Constant.currencySymbol} ${item.price! % 1 == 0 ? item.price!.toInt() : item.price} per month';
    } else {
      salaryText = 'Negotiable Salary';
    }

    // Experience formatting
    final rawExp = _getJobCustomField(
        item, ['minimum work experience', 'work experience', 'experience']);
    String expText = '0-1 Years Exp';
    if (rawExp != null && rawExp.trim().isNotEmpty) {
      expText = rawExp.toLowerCase().contains('exp') ? rawExp : '$rawExp Exp';
    }

    // Education formatting
    final rawEdu = _getJobCustomField(item, [
      'education qualifications',
      'minimum education level',
      'education level',
      'qualification'
    ]);
    final eduText =
        (rawEdu != null && rawEdu.trim().isNotEmpty) ? rawEdu : 'N/A';

    // Location formatting
    final locParts = <String>[];
    if (item.area != null && item.area!.trim().isNotEmpty) {
      locParts.add(item.area!.trim());
    }
    if (item.city != null &&
        item.city!.trim().isNotEmpty &&
        !locParts.contains(item.city!.trim())) {
      locParts.add(item.city!.trim());
    }
    if (locParts.isEmpty) {
      if (item.state != null && item.state!.trim().isNotEmpty) {
        locParts.add(item.state!.trim());
      }
      if (item.country != null &&
          item.country!.trim().isNotEmpty &&
          !locParts.contains(item.country!.trim())) {
        locParts.add(item.country!.trim());
      }
    }
    final locationText = locParts.isNotEmpty
        ? locParts.join(', ')
        : (item.address?.trim() ?? 'Dushanbe');

    // Date formatting
    final dateText = _formatJobDate(item.created);

    // Badges based on condition
    final isFeatured = item.isFeature == true;

    return Container(
      // margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: context.color.secondaryColor,
        // borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: context.color.borderColor.withValues(alpha: 0.5),
        ),
        boxShadow: [],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          // borderRadius: BorderRadius.circular(14),
          onTap: () => _navigateToDetails(context, item),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Badge (if applicable)
                if (isFeatured) ...[
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2563EB),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      "FEATURED",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],

                // Job Title
                Text(
                  item.name?.trim() ?? "Job Opportunity",
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: context.color.textDefaultColor,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),

                // Company Name
                Text(
                  companyName,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: context.color.textLightColor.withValues(alpha: 0.9),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 10),

                // Salary Row
                Row(
                  children: [
                    Icon(
                      Icons.payments_outlined,
                      size: 16,
                      color:
                          context.color.textDefaultColor.withValues(alpha: 0.8),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        salaryText,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: context.color.textDefaultColor
                              .withValues(alpha: 0.85),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),

                // Experience & Education Row
                Row(
                  children: [
                    // Experience
                    Icon(
                      Icons.business_center_outlined,
                      size: 16,
                      color:
                          context.color.textDefaultColor.withValues(alpha: 0.8),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      expText,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: context.color.textDefaultColor
                            .withValues(alpha: 0.85),
                      ),
                    ),
                    const SizedBox(width: 16),

                    // Education
                    Icon(
                      Icons.school_outlined,
                      size: 16,
                      color:
                          context.color.textDefaultColor.withValues(alpha: 0.8),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        eduText,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: context.color.textDefaultColor
                              .withValues(alpha: 0.85),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),

                // Location & Date Row
                Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 16,
                      color:
                          context.color.textDefaultColor.withValues(alpha: 0.8),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        locationText,
                        style: TextStyle(
                          fontSize: 13,
                          color: context.color.textDefaultColor
                              .withValues(alpha: 0.85),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      dateText,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.color.textLightColor,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPropertyCard(BuildContext context, ItemModel item) {
    final hasGallery =
        item.galleryImages != null && item.galleryImages!.isNotEmpty;
    final totalPhotos = hasGallery ? item.galleryImages!.length + 1 : 1;
    final pricePeriod = _getPricePeriod(item);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: context.color.secondaryColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: context.color.borderColor.withValues(alpha: 0.5),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _navigateToDetails(context, item),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. IMAGE STACK
            Stack(
              children: [
                ClipRRect(
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(15)),
                  child: SizedBox(
                    height: 210,
                    width: double.infinity,
                    child: UiUtils.getImage(
                      item.image ?? "",
                      fit: BoxFit.cover,
                      height: 210,
                      width: double.infinity,
                    ),
                  ),
                ),

                // Top-Left Verified Badge
                if (item.isFeature == true ||
                    item.status == "approved" ||
                    item.status == "1" ||
                    item.user?.isVerified == 1)
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(6),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 4,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.verified_rounded,
                            size: 14,
                            color: Color(0xFF2563EB),
                          ),
                          SizedBox(width: 4),
                          Text(
                            "VERIFIED USER",
                            style: TextStyle(
                              color: Color(0xFF2563EB),
                              fontWeight: FontWeight.w800,
                              fontSize: 10.5,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // Top-Right Favorite Button
                Positioned(
                  top: 10,
                  right: 10,
                  child: _favButton(context, item),
                ),

                // Bottom-Left Photos Count Badge
                Positioned(
                  bottom: 10,
                  left: 10,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.photo_camera_outlined,
                          size: 13,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          "1/$totalPhotos",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Bottom-Center Indicator dots
                Positioned(
                  bottom: 12,
                  left: 0,
                  right: 0,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      min(totalPhotos, 5),
                      (dotIdx) => Container(
                        width: dotIdx == 0 ? 8 : 6,
                        height: dotIdx == 0 ? 8 : 6,
                        margin: const EdgeInsets.symmetric(horizontal: 2.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: dotIdx == 0
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.5),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),

            // 2. CONTENT DETAILS
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Price Line
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        "${Constant.currencySymbol} ${item.price != null ? item.price!.toString().priceFormate(disabled: Constant.isNumberWithSuffix == false) : '0'}",
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: context.color.textDefaultColor,
                        ),
                      ),
                      if (pricePeriod != null) ...[
                        const SizedBox(width: 6),
                        Text(
                          pricePeriod,
                          style: TextStyle(
                            fontSize: 13,
                            color: context.color.textLightColor,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Features row (beds, baths, sqft)
                  _buildPropertyFeatures(item),

                  // Title
                  Text(
                    item.name?.firstUpperCase() ?? "",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: context.color.textDefaultColor,
                    ),
                  ),
                  const SizedBox(height: 6),

                  // Location
                  if (item.address != null &&
                      item.address!.trim().isNotEmpty) ...[
                    Row(
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: 14,
                          color: context.color.textLightColor,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            item.address?.trim() ?? "",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: context.color.textLightColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ] else
                    const SizedBox(height: 8),

                  // Action Buttons
                  Builder(
                    builder: (context) {
                      final allCategoryIds = item.allCategoryIds ?? '';
                      final catIdList = allCategoryIds
                          .split(',')
                          .map((e) => e.trim())
                          .toList();
                      final isJobItem = catIdList.contains('4') ||
                          catIdList.contains('356') ||
                          catIdList.contains('357') ||
                          item.categoryId == 4 ||
                          item.categoryId == 356 ||
                          item.categoryId == 357 ||
                          (item.category?.slug ?? '')
                              .toLowerCase()
                              .contains('job') ||
                          (item.category?.name ?? '')
                              .toLowerCase()
                              .contains('job') ||
                          widget.categoryName.toLowerCase().contains('job');

                      final isHireTalent = catIdList.contains('357') ||
                          item.categoryId == 357 ||
                          (item.category?.slug ?? '')
                              .toLowerCase()
                              .contains('recruit') ||
                          (item.category?.name ?? '')
                              .toLowerCase()
                              .contains('recruit') ||
                          (item.category?.slug ?? '')
                              .toLowerCase()
                              .contains('hire') ||
                          (item.category?.name ?? '')
                              .toLowerCase()
                              .contains('hire');

                      final isOwnedHiringPost =
                          item.isHiringPost && _isOwnedByCurrentUser(item);

                      if (isOwnedHiringPost) {
                        final isUpdating = item.id != null &&
                            _deactivatingHiringItemIds.contains(item.id);
                        return InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: isUpdating
                              ? null
                              : () => _deactivateOwnedHiringPost(item),
                          child: Container(
                            height: 38,
                            decoration: BoxDecoration(
                              color: Colors.amber.shade800,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (isUpdating)
                                  const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                else
                                  const Icon(
                                    Icons.pause_circle_outline_rounded,
                                    size: 17,
                                    color: Colors.white,
                                  ),
                                const SizedBox(width: 6),
                                const Text(
                                  "Deactivate Ad",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      if (isJobItem) {
                        if (isHireTalent) {
                          return InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => _navigateToDetails(context, item),
                            child: Container(
                              height: 38,
                              decoration: BoxDecoration(
                                color: const Color(0xFF1E88E5),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.description_outlined,
                                    size: 16,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    "See CV & Details",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        } else {
                          return InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => _navigateToDetails(context, item),
                            child: Container(
                              height: 38,
                              decoration: BoxDecoration(
                                color: const Color(0xFFD31027),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.assignment_turned_in_outlined,
                                    size: 16,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    "Apply Now",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }
                      }

                      if (item.isClassifiedsCategory) {
                        return InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => _openChat(context, item),
                          child: Container(
                            height: 38,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: const Color(0xFFDBEAFE),
                                width: 1,
                              ),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.chat_outlined,
                                  size: 16,
                                  color: Color(0xFF2563EB),
                                ),
                                SizedBox(width: 6),
                                Text(
                                  "Chat",
                                  style: TextStyle(
                                    color: Color(0xFF2563EB),
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      if (!item.hasVisiblePhoneNumber &&
                          !item.isMotorsCategory) {
                        return const SizedBox.shrink();
                      }

                      return Row(
                        children: [
                          if (item.hasVisiblePhoneNumber) ...[
                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => _launchCall(item.sellerPhone),
                                child: Container(
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFEF2F2),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: const Color(0xFFFEE2E2),
                                      width: 1,
                                    ),
                                  ),
                                  child: const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.phone_outlined,
                                        size: 16,
                                        color: Color(0xFFDC2626),
                                      ),
                                      SizedBox(width: 5),
                                      Text(
                                        "Call",
                                        style: TextStyle(
                                          color: Color(0xFFDC2626),
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),

                            // WhatsApp is available only when the seller
                            // exposes the item phone number.
                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => _launchWhatsApp(item),
                                child: Container(
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF0FDF4),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: const Color(0xFFDCFCE7),
                                      width: 1,
                                    ),
                                  ),
                                  child: const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.chat_outlined,
                                        size: 16,
                                        color: Color(0xFF16A34A),
                                      ),
                                      SizedBox(width: 5),
                                      Text(
                                        "WhatsApp",
                                        style: TextStyle(
                                          color: Color(0xFF16A34A),
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                          if (item.isMotorsCategory) ...[
                            if (item.hasVisiblePhoneNumber)
                              const SizedBox(width: 8),
                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => _openChat(context, item),
                                child: Container(
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF5F3FF),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: const Color(0xFFEDE9FE),
                                      width: 1,
                                    ),
                                  ),
                                  child: const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.forum_outlined,
                                        size: 16,
                                        color: Color(0xFF7C3AED),
                                      ),
                                      SizedBox(width: 5),
                                      Text(
                                        'Chat',
                                        style: TextStyle(
                                          color: Color(0xFF7C3AED),
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return bodyWidget();
  }

  Widget bodyWidget() {
    return AnnotatedRegion(
      value: UiUtils.getSystemUiOverlayStyle(
        context: context,
        statusBarColor: context.color.secondaryColor,
      ),
      child: PopScope(
        canPop: true,
        onPopInvokedWithResult: (isPop, re) {
          Constant.itemFilter = null;
        },
        child: Scaffold(
          backgroundColor: context.color.backgroundColor,
          floatingActionButton: _buildFloatingBottomBar(),
          floatingActionButtonLocation:
              FloatingActionButtonLocation.centerFloat,
          body: SafeArea(
            bottom: false,
            child: RefreshIndicator(
              backgroundColor: context.color.backgroundColor,
              onRefresh: () async {
                searchbody = {};
                _fetchFilteredItems();
              },
              color: context.color.territoryColor,
              child: SingleChildScrollView(
                controller: controller,
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 6),
                    _buildLocationHeader(),
                    _buildSubHeader(),
                    const SizedBox(height: 6),
                    _buildFilterChips(),
                    // verified badge rendered on item cards
                    const SizedBox(height: 4),
                    fetchItems(),
                    SizedBox(
                      height: 110 + MediaQuery.of(context).padding.bottom,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void getFilterValue(ItemFilterModel model) {
    filter = model;
    setState(() {});
  }

  Widget bottomWidget() {
    return Container(
      decoration: BoxDecoration(
        color: context.color.secondaryColor,
        border: Border(
          top: BorderSide(
            color: context.color.borderColor.withValues(alpha: 0.5),
            width: 1,
          ),
        ),
      ),
      padding: EdgeInsets.only(
        top: 10,
        bottom: MediaQuery.of(context).padding.bottom + 10,
      ),
      child: Row(
        children: [
          Expanded(
            child: filterByWidget(),
          ),
          SizedBox(
            height: 24,
            child: VerticalDivider(
              color: context.color.borderColor.withValues(alpha: 0.5),
              thickness: 1,
            ),
          ),
          Expanded(
            child: sortByWidget(),
          ),
        ],
      ),
    );
  }

  Widget filterByWidget() {
    return InkWell(
      onTap: () {
        Navigator.pushNamed(
          context,
          Routes.filterScreen,
          arguments: {
            "update": getFilterValue,
            "from": "itemsList",
            "categoryIds": _currentCategoryIds
          },
        ).then((value) {
          if (value == true && filter != null) {
            ItemFilterModel updatedFilter =
                filter!.copyWith(categoryId: widget.categoryId);

            context.read<FetchItemFromCategoryCubit>().fetchItemFromCategory(
                  categoryId: int.parse(widget.categoryId),
                  search: searchController.text,
                  filter: updatedFilter,
                );
          }
          setState(() {});
        });
      },
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 16, // smaller icon height
              width: 16, // smaller icon width
              child: UiUtils.getSvg(
                AppIcons.filterByIcon,
                color: context.color.textDefaultColor,
              ),
            ),
            const SizedBox(width: 7),
            Text("filterTitle".translate(context)),
          ],
        ),
      ),
    );
  }

  Widget sortByWidget() {
    return InkWell(
      onTap: showSortByBottomSheet,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            UiUtils.getSvg(AppIcons.sortByIcon,
                color: context.color.textDefaultColor),
            const SizedBox(width: 7),
            Text("sortBy".translate(context)),
          ],
        ),
      ),
    );
  }

  void showSortByBottomSheet() {
    showModalBottomSheet(
      context: context,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(8.0),
          topRight: Radius.circular(8.0),
        ),
      ),
      isScrollControlled: true,
      builder: (BuildContext context) {
        return Material(
          color: context.color.secondaryColor,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(8),
            topRight: Radius.circular(8),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(top: 8.0),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3),
                      color: context.color.borderColor,
                    ),
                    height: 6,
                    width: 60,
                  ),
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: 17, horizontal: 20),
                child: Text(
                  'sortBy'.translate(context),
                  textAlign: TextAlign.start,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: context.color.textDefaultColor,
                  ),
                ),
              ),
              Divider(
                  height: 1,
                  color: context.color.borderColor.withValues(alpha: 0.35)),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text(
                  'default'.translate(context),
                  style: TextStyle(
                      color: context.color.textDefaultColor, fontSize: 14),
                ),
                onTap: () {
                  Navigator.pop(context);
                  final catIdInt = _activeCategoryId;
                  context
                      .read<FetchItemFromCategoryCubit>()
                      .fetchItemFromCategory(
                          categoryId: catIdInt,
                          search: searchController.text.toString(),
                          sortBy: null,
                          filter: filter);

                  setState(() {
                    sortBy = null;
                    FocusManager.instance.primaryFocus?.unfocus();
                  });
                },
              ),
              Divider(
                  height: 1,
                  color: context.color.borderColor.withValues(alpha: 0.35)),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text(
                  'newToOld'.translate(context),
                  style: TextStyle(
                      color: context.color.textDefaultColor, fontSize: 14),
                ),
                onTap: () {
                  Navigator.pop(context);
                  final catIdInt = _activeCategoryId;
                  context
                      .read<FetchItemFromCategoryCubit>()
                      .fetchItemFromCategory(
                          categoryId: catIdInt,
                          search: searchController.text.toString(),
                          sortBy: "new-to-old",
                          filter: filter);
                  setState(() {
                    sortBy = "new-to-old";
                    FocusManager.instance.primaryFocus?.unfocus();
                  });
                },
              ),
              Divider(
                  height: 1,
                  color: context.color.borderColor.withValues(alpha: 0.35)),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text(
                  'oldToNew'.translate(context),
                  style: TextStyle(
                      color: context.color.textDefaultColor, fontSize: 14),
                ),
                onTap: () {
                  Navigator.pop(context);
                  final catIdInt = _activeCategoryId;
                  context
                      .read<FetchItemFromCategoryCubit>()
                      .fetchItemFromCategory(
                          categoryId: catIdInt,
                          search: searchController.text.toString(),
                          sortBy: "old-to-new",
                          filter: filter);
                  setState(() {
                    sortBy = "old-to-new";
                    FocusManager.instance.primaryFocus?.unfocus();
                  });
                },
              ),
              Divider(
                  height: 1,
                  color: context.color.borderColor.withValues(alpha: 0.35)),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text(
                  'priceHighToLow'.translate(context),
                  style: TextStyle(
                      color: context.color.textDefaultColor, fontSize: 14),
                ),
                onTap: () {
                  Navigator.pop(context);
                  final catIdInt = _activeCategoryId;
                  context
                      .read<FetchItemFromCategoryCubit>()
                      .fetchItemFromCategory(
                          categoryId: catIdInt,
                          search: searchController.text.toString(),
                          sortBy: "price-high-to-low",
                          filter: filter);
                  setState(() {
                    sortBy = "price-high-to-low";
                    FocusManager.instance.primaryFocus?.unfocus();
                  });
                },
              ),
              Divider(
                  height: 1,
                  color: context.color.borderColor.withValues(alpha: 0.35)),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text(
                  'priceLowToHigh'.translate(context),
                  style: TextStyle(
                      color: context.color.textDefaultColor, fontSize: 14),
                ),
                onTap: () {
                  Navigator.pop(context);
                  final catIdInt = _activeCategoryId;
                  context
                      .read<FetchItemFromCategoryCubit>()
                      .fetchItemFromCategory(
                          categoryId: catIdInt,
                          search: searchController.text.toString(),
                          sortBy: "price-low-to-high",
                          filter: filter);
                  setState(() {
                    sortBy = "price-low-to-high";
                    FocusManager.instance.primaryFocus?.unfocus();
                  });
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget fetchItems() {
    return BlocBuilder<FetchItemFromCategoryCubit, FetchItemFromCategoryState>(
        builder: (context, state) {
      if (state is FetchItemFromCategoryInProgress) {
        return ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
          itemCount: 5,
          itemBuilder: (context, index) {
            return buildItemsShimmer(context);
          },
        );
      }

      if (state is FetchItemFromCategoryFailure) {
        return Center(
          child: NoDataFound(
            mainMessage: "Could not load listings",
            subMessage: state.errorMessage,
            actionLabel: "Retry",
            onTap: () {
              final catIdInt = _activeCategoryId;
              context
                  .read<FetchItemFromCategoryCubit>()
                  .fetchItemFromCategory(
                      categoryId: catIdInt,
                      search: searchController.text.toString(),
                      sortBy: sortBy,
                      filter: filter);
            },
          ),
        );
      }
      if (state is FetchItemFromCategorySuccess) {
        if (state.itemModel.isEmpty) {
          final hasFilters = _activeFiltersCount > 0;
          return Center(
            child: NoDataFound(
              mainMessage: "No matching ads",
              subMessage: hasFilters
                  ? "Try clearing some filters or broadening your location."
                  : "Try a different search term or location.",
              actionLabel: hasFilters ? "Clear Filters" : "Retry",
              onTap: () {
                final catIdInt = _activeCategoryId;
                if (hasFilters) {
                  setState(() {
                    filter = null;
                    searchController.clear();
                  });
                }
                context
                    .read<FetchItemFromCategoryCubit>()
                    .fetchItemFromCategory(
                        categoryId: catIdInt,
                        search: searchController.text.toString(),
                        sortBy: sortBy,
                        filter: filter);
              },
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            mainChildren(state.itemModel),
            if (state.isLoadingMore)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(child: UiUtils.progress()),
              ),
          ],
        );
      }
      return const SizedBox.shrink();
    });
  }

  void _navigateToDetails(BuildContext context, ItemModel item) {
    Navigator.pushNamed(
      context,
      Routes.adDetailsScreen,
      arguments: {'model': item},
    );
  }

  Widget mainChildren(List<ItemModel> items) {
    List<ItemModel> filteredItems = List.from(items);

    if (_showVerifiedOnly) {
      filteredItems = filteredItems
          .where((i) =>
              i.isFeature == true || i.status == "approved" || i.status == "1")
          .toList();
    }

    if (filteredItems.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 40),
        child: Center(
          child: Text(
            "No items found matching criteria",
            style: TextStyle(
              color: context.color.textLightColor,
              fontSize: 14,
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildResultsAndSortHeader(filteredItems.length),
        GridView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            childAspectRatio: 0.66,
            crossAxisSpacing: 12,
            mainAxisSpacing: 14,
          ),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: filteredItems.length,
      itemBuilder: (context, index) {
        ItemModel item = filteredItems[index];
        if (_isJobItem(item)) {
          return _buildJobCard(context, item);
        }
        return _buildListingGridCard(context, item);
      },
        ),
      ],
    );
  }

  Widget _buildListingGridCard(BuildContext context, ItemModel item) {
    final bool isPromoted = item.isFeature == true;
    final bool isVerified =
        item.user?.isVerified == 1 || item.user?.isVerified == true;

    final formattedPrice = item.price != null
        ? item.price!.toInt().toString().replaceAllMapped(
              RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
              (m) => '${m[1]} ',
            )
        : null;

    final imageSrc = item.image?.isNotEmpty == true
        ? item.image!
        : (item.galleryImages?.isNotEmpty == true
            ? item.galleryImages!.first.image ?? ''
            : '');

    return Container(
      decoration: BoxDecoration(
        color: context.color.secondaryColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFE2E8F0),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _navigateToDetails(context, item),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  ClipRRect(
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(15)),
                    child: SizedBox(
                      height: 140,
                      width: double.infinity,
                      child: imageSrc.isNotEmpty
                          ? UiUtils.imageType(imageSrc, fit: BoxFit.cover)
                          : Container(
                              color: const Color(0xFFF1F5F9),
                              child: const Icon(
                                Icons.image_outlined,
                                size: 36,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                    ),
                  ),
                  if (isPromoted)
                    Positioned(
                      bottom: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF9500),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'Promoted',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: _favButton(context, item),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: context.color.textDefaultColor,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 5),
                    if (formattedPrice != null)
                      Text(
                        '$formattedPrice TJS',
                        style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w900,
                          color: context.color.textDefaultColor,
                          letterSpacing: -0.2,
                        ),
                      ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 13,
                          color: Color(0xFF64748B),
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            item.city?.isNotEmpty == true
                                ? item.city!
                                : (item.address ?? 'Dushanbe'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        if (isVerified) ...[
                          Image.asset('assets/icons/verified.png', width: 13, height: 13),
                          const SizedBox(width: 3),
                          const Text(
                            'Verified',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF007AFF),
                            ),
                          ),
                        ] else ...[
                          const Icon(Icons.access_time_rounded, size: 12, color: Color(0xFF94A3B8)),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              item.created?.trim().isNotEmpty == true ? item.created!.formatDate() : (item.category?.name ?? ''),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Color(0xFF64748B)),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (false) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: const [
                          Icon(
                            Icons.check_circle_rounded,
                            size: 13,
                            color: Color(0xFF007AFF),
                          ),
                          SizedBox(width: 3),
                          Text(
                            'Verified',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF007AFF),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildResultsAndSortHeader(int totalCount) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            "$totalCount results",
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: Color(0xFF64748B),
            ),
          ),
          InkWell(
            onTap: showSortByBottomSheet,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    "Sort: ${_currentSortLabel()}",
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: context.color.textDefaultColor,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: context.color.textDefaultColor,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _currentSortLabel() {
    switch (sortBy) {
      case 'new-to-old':
        return 'Newest';
      case 'old-to-new':
        return 'Oldest';
      case 'price-low-to-high':
        return 'Price: Low to High';
      case 'price-high-to-low':
        return 'Price: High to Low';
      default:
        return 'Newest';
    }
  }

  // (legacy dead code removed)
      

  Widget buildItemsShimmer(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8.0),
      child: Container(
        height: 120.rh(context),
        decoration: BoxDecoration(
            border: Border.all(width: 1.5, color: context.color.borderColor),
            color: context.color.secondaryColor,
            borderRadius: BorderRadius.circular(18)),
        child: Row(
          children: [
            CustomShimmer(
              height: 120.rh(context),
              width: 100.rw(context),
            ),
            SizedBox(
              width: 10.rw(context),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                CustomShimmer(
                  width: 100.rw(context),
                  height: 10,
                  borderRadius: 7,
                ),
                CustomShimmer(
                  width: 150.rw(context),
                  height: 10,
                  borderRadius: 7,
                ),
                CustomShimmer(
                  width: 120.rw(context),
                  height: 10,
                  borderRadius: 7,
                ),
                CustomShimmer(
                  width: 80.rw(context),
                  height: 10,
                  borderRadius: 7,
                )
              ],
            )
          ],
        ),
      ),
    );
  }
}
