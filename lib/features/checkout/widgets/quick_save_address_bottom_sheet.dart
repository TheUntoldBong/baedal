import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:stackfood_multivendor/common/widgets/custom_bottom_sheet_widget.dart';
import 'package:stackfood_multivendor/common/widgets/custom_button_widget.dart';
import 'package:stackfood_multivendor/common/widgets/custom_snackbar_widget.dart';
import 'package:stackfood_multivendor/common/widgets/custom_text_field_widget.dart';
import 'package:stackfood_multivendor/features/address/controllers/address_controller.dart';
import 'package:stackfood_multivendor/features/address/domain/models/address_model.dart';
import 'package:stackfood_multivendor/features/address/screens/set_location_screen.dart';
import 'package:stackfood_multivendor/features/checkout/controllers/checkout_controller.dart';
import 'package:stackfood_multivendor/features/location/controllers/location_controller.dart';
import 'package:stackfood_multivendor/features/location/domain/models/zone_response_model.dart';
import 'package:stackfood_multivendor/features/profile/controllers/profile_controller.dart';
import 'package:stackfood_multivendor/helper/address_helper.dart';
import 'package:stackfood_multivendor/helper/responsive_helper.dart';
import 'package:stackfood_multivendor/helper/route_helper.dart';
import 'package:stackfood_multivendor/util/color_resources.dart';
import 'package:stackfood_multivendor/util/dimensions.dart';
import 'package:stackfood_multivendor/util/styles.dart';

Future<void> showQuickSaveAddressBottomSheet({AddressModel? initialAddress}) async {
  if (ResponsiveHelper.isDesktop(Get.context)) {
    await Get.dialog<AddressModel?>(
      Dialog(
        backgroundColor: Colors.transparent,
        child: QuickSaveAddressBottomSheet(initialAddress: initialAddress),
      ),
    );
  } else {
    showCustomBottomSheet(
      child: QuickSaveAddressBottomSheet(initialAddress: initialAddress),
    );
  }
}

class QuickSaveAddressBottomSheet extends StatefulWidget {
  final AddressModel? initialAddress;
  const QuickSaveAddressBottomSheet({super.key, this.initialAddress});

  @override
  State<QuickSaveAddressBottomSheet> createState() => _QuickSaveAddressBottomSheetState();
}

class _QuickSaveAddressBottomSheetState extends State<QuickSaveAddressBottomSheet> {
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _houseController = TextEditingController();
  final TextEditingController _floorController = TextEditingController();
  final TextEditingController _streetController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();

  final List<String> _addressTypes = ['home', 'office', 'others'];
  String _selectedType = 'home';

  String? _latitude;
  String? _longitude;
  int? _zoneId;
  List<int>? _zoneIds;
  List<ZoneData>? _zoneData;
  bool _isSaving = false;
  bool _isResolvingAddress = false;

  @override
  void initState() {
    super.initState();
    _initFields();
  }

  @override
  void dispose() {
    _addressController.dispose();
    _houseController.dispose();
    _floorController.dispose();
    _streetController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  void _initFields() {
    final checkoutController = Get.find<CheckoutController>();
    final addressController = Get.find<AddressController>();
    final userInfo = Get.find<ProfileController>().userInfoModel;

    final AddressModel? baseAddress =
        widget.initialAddress ?? checkoutController.address ?? AddressHelper.getAddressFromSharedPref();

    _latitude = baseAddress?.latitude;
    _longitude = baseAddress?.longitude;
    _zoneId = baseAddress?.zoneId;
    _zoneIds = baseAddress?.zoneIds;
    _zoneData = baseAddress?.zoneData;

    final String rawAddress = baseAddress?.address?.trim() ?? '';
    if (LocationController.isValidAddressText(rawAddress) && rawAddress != 'Current Location') {
      _addressController.text = rawAddress;
    } else if (_latitude != null && _longitude != null) {
      _resolveAddressFromCoords(_latitude!, _longitude!);
    }

    _houseController.text = baseAddress?.house?.trim() ?? '';
    _floorController.text = baseAddress?.floor?.trim() ?? '';
    _streetController.text = baseAddress?.road?.trim() ?? '';

    final fullName = '${userInfo?.fName ?? ''} ${userInfo?.lName ?? ''}'.trim();
    _nameController.text = (baseAddress?.contactPersonName?.trim().isNotEmpty ?? false)
        ? baseAddress!.contactPersonName!.trim()
        : fullName;
    _phoneController.text = (baseAddress?.contactPersonNumber?.trim().isNotEmpty ?? false)
        ? baseAddress!.contactPersonNumber!.trim()
        : (userInfo?.phone?.trim() ?? '');

    final existingTypes = addressController.addressList?.map((a) => a.addressType).toSet() ?? {};
    if (existingTypes.contains('home')) {
      _selectedType = existingTypes.contains('office') ? 'others' : 'office';
    } else {
      _selectedType = 'home';
    }
  }

  Future<void> _resolveAddressFromCoords(String latStr, String lngStr) async {
    final double? lat = double.tryParse(latStr);
    final double? lng = double.tryParse(lngStr);
    if (lat == null || lng == null) return;

    if (mounted) setState(() => _isResolvingAddress = true);
    try {
      final resolved = await Get.find<LocationController>().getAddressFromGeocode(
        LatLng(lat, lng),
        showSnackBar: false,
      );
      if (mounted && LocationController.isValidAddressText(resolved) && _addressController.text.trim().isEmpty) {
        _addressController.text = resolved;
      }
    } finally {
      if (mounted) setState(() => _isResolvingAddress = false);
    }
  }

  Future<void> _pickOnMap() async {
    final result = await Get.toNamed(
      RouteHelper.getSetLocationRoute(),
      arguments: SetLocationScreen(initialAddress: _addressController.text.trim()),
    );
    if (result != null && result is AddressModel && mounted) {
      setState(() {
        _latitude = result.latitude;
        _longitude = result.longitude;
        _zoneId = result.zoneId;
        _zoneIds = result.zoneIds;
        _zoneData = result.zoneData;
        if (LocationController.isValidAddressText(result.address)) {
          _addressController.text = result.address!.trim();
        }
      });
    }
  }

  AddressModel? _findSavedAddressMatch(List<AddressModel>? list, AddressModel target) {
    if (list == null || list.isEmpty) return null;
    final double? targetLat = double.tryParse(target.latitude ?? '');
    final double? targetLng = double.tryParse(target.longitude ?? '');

    AddressModel? bestMatch;
    double bestDist = double.infinity;

    for (final addr in list) {
      if (addr.id == null || addr.id! <= 0) continue;
      if (targetLat != null && targetLng != null && addr.latitude != null && addr.longitude != null) {
        final lat = double.tryParse(addr.latitude!);
        final lng = double.tryParse(addr.longitude!);
        if (lat != null && lng != null) {
          final dist = Geolocator.distanceBetween(targetLat, targetLng, lat, lng);
          if (dist <= 60.0 && dist < bestDist) {
            bestDist = dist;
            bestMatch = addr;
          }
        }
      }
    }

    if (bestMatch != null) return bestMatch;

    // Fallback: pick most recently created address matching text
    final matchesByText = list.where(
      (a) => (a.id ?? 0) > 0 && a.address?.trim() == target.address?.trim(),
    ).toList();
    if (matchesByText.isNotEmpty) {
      matchesByText.sort((a, b) => (b.id ?? 0).compareTo(a.id ?? 0));
      return matchesByText.first;
    }

    return null;
  }

  Future<void> _saveAndContinue() async {
    final String addressText = _addressController.text.trim();
    if (!LocationController.isValidAddressText(addressText) || addressText == 'Current Location') {
      showCustomSnackBar('Please enter your delivery address');
      return;
    }
    if (_latitude == null || _longitude == null) {
      showCustomSnackBar('pick_an_address'.tr);
      return;
    }
    final String contactName = _nameController.text.trim();
    final String contactPhone = _phoneController.text.trim();
    if (contactName.isEmpty) {
      showCustomSnackBar('please_provide_contact_person_name'.tr);
      return;
    }
    if (contactPhone.isEmpty) {
      showCustomSnackBar('please_enter_contact_person_number'.tr);
      return;
    }

    setState(() => _isSaving = true);
    try {
      final locationController = Get.find<LocationController>();
      final checkoutController = Get.find<CheckoutController>();
      final addressController = Get.find<AddressController>();

      final ZoneResponseModel zoneResponse = await locationController.getZone(_latitude, _longitude, false);
      if (!zoneResponse.isSuccess || zoneResponse.zoneIds.isEmpty) {
        showCustomSnackBar('service_not_available_in_current_location'.tr);
        return;
      }

      _zoneId = zoneResponse.zoneIds[0];
      _zoneIds = zoneResponse.zoneIds;
      _zoneData = zoneResponse.zoneData;

      final int? restaurantZoneId = checkoutController.restaurant?.zoneId;
      if (restaurantZoneId != null && !_zoneIds!.contains(restaurantZoneId)) {
        showCustomSnackBar('your_selected_location_is_from_different_zone'.tr);
        return;
      }

      final AddressModel newAddress = AddressModel(
        addressType: _selectedType,
        contactPersonName: contactName,
        contactPersonNumber: contactPhone,
        address: addressText,
        latitude: _latitude,
        longitude: _longitude,
        zoneId: _zoneId,
        zoneIds: _zoneIds,
        zoneData: _zoneData,
        road: _streetController.text.trim(),
        house: _houseController.text.trim(),
        floor: _floorController.text.trim(),
      );

      final response = await addressController.addAddress(
        newAddress,
        restaurantZoneId != null,
        restaurantZoneId,
      );

      if (!response.isSuccess) {
        showCustomSnackBar(response.message);
        return;
      }

      AddressModel savedAddress = _findSavedAddressMatch(addressController.addressList, newAddress) ?? newAddress;
      savedAddress.zoneId ??= _zoneId;
      savedAddress.zoneIds ??= _zoneIds;
      savedAddress.zoneData ??= _zoneData;

      locationController.markManualAddressSelected();
      checkoutController.insertAddresses(savedAddress, notify: true, isLive: false);
      await AddressHelper.saveAddressInSharedPref(savedAddress);

      if (checkoutController.restaurant != null && savedAddress.latitude != null && savedAddress.longitude != null) {
        final lat = double.tryParse(savedAddress.latitude!);
        final lng = double.tryParse(savedAddress.longitude!);
        final rLat = double.tryParse(checkoutController.restaurant!.latitude ?? '');
        final rLng = double.tryParse(checkoutController.restaurant!.longitude ?? '');
        if (lat != null && lng != null && rLat != null && rLng != null) {
          checkoutController.getDistanceInKM(LatLng(lat, lng), LatLng(rLat, rLng));
        }
      }

      if (mounted) {
        Get.back(result: savedAddress);
      }
      showCustomSnackBar(response.message, isError: false);
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveHelper.isDesktop(context);
    final bool showContactInputs = _nameController.text.trim().isEmpty || _phoneController.text.trim().isEmpty;

    return Container(
      width: isDesktop ? 500 : context.width,
      padding: EdgeInsets.only(
        left: Dimensions.paddingLarge,
        right: Dimensions.paddingLarge,
        top: Dimensions.paddingDefault,
        bottom: MediaQuery.of(context).viewInsets.bottom + Dimensions.paddingLarge,
      ),
      decoration: BoxDecoration(
        color: context.surfaceContainer,
        borderRadius: BorderRadius.vertical(
          top: const Radius.circular(20),
          bottom: Radius.circular(isDesktop ? 20 : 0),
        ),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                height: 5,
                width: 40,
                decoration: BoxDecoration(
                  color: context.bgNeutralMedium,
                  borderRadius: BorderRadius.circular(Dimensions.radiusDefault),
                ),
              ),
            ),
            const SizedBox(height: Dimensions.paddingDefault),

            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Save Delivery Address', style: context.heading.large.strong),
                      const SizedBox(height: 2),
                      Text(
                        'Confirm & save your delivery address to place this order.',
                        style: context.body.small.regular.overrideWith(color: context.textBaseMedium),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Get.back(),
                  icon: Icon(Icons.close, color: context.iconBaseMedium),
                ),
              ],
            ),
            const SizedBox(height: Dimensions.paddingDefault),

            // Detected Address + Pin on Map toggle
            Container(
              padding: const EdgeInsets.all(Dimensions.paddingSmall),
              decoration: BoxDecoration(
                color: context.surface,
                borderRadius: BorderRadius.circular(Dimensions.radiusDefault),
                border: Border.all(color: context.outline.withValues(alpha: 0.4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.location_on_rounded, size: 18, color: context.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'delivery_address'.tr,
                          style: context.subHeading.small.semiBold,
                        ),
                      ),
                      InkWell(
                        onTap: _pickOnMap,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: context.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(Dimensions.radiusSmall),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.map_outlined, size: 14, color: context.primary),
                              const SizedBox(width: 4),
                              Text(
                                'set_from_map'.tr,
                                style: context.body.small.semiBold.overrideWith(color: context.primary),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Dimensions.paddingSmall),
                  CustomTextFieldWidget(
                    hintText: _isResolvingAddress ? 'fetching_location'.tr : 'Enter delivery address',
                    controller: _addressController,
                    maxLines: 2,
                    showBorder: true,
                    inputType: TextInputType.streetAddress,
                  ),
                ],
              ),
            ),
            const SizedBox(height: Dimensions.paddingDefault),

            // Save As Chips
            Text('address_type'.tr, style: context.subHeading.small.semiBold),
            const SizedBox(height: Dimensions.paddingSmall),
            Row(
              children: _addressTypes.map((type) {
                final bool selected = _selectedType == type;
                final IconData icon = type == 'home'
                    ? Icons.home_outlined
                    : type == 'office'
                        ? Icons.work_outline
                        : Icons.location_on_outlined;
                return Padding(
                  padding: const EdgeInsets.only(right: Dimensions.paddingSmall),
                  child: InkWell(
                    onTap: () => setState(() => _selectedType = type),
                    borderRadius: BorderRadius.circular(Dimensions.radiusDefault),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: selected ? context.primary.withValues(alpha: 0.12) : context.surface,
                        borderRadius: BorderRadius.circular(Dimensions.radiusDefault),
                        border: Border.all(
                          color: selected ? context.primary : context.outline.withValues(alpha: 0.5),
                          width: selected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 16, color: selected ? context.primary : context.iconBaseMedium),
                          const SizedBox(width: 6),
                          Text(
                            type.tr,
                            style: selected
                                ? context.body.defaultSize.semiBold.overrideWith(color: context.primary)
                                : context.body.defaultSize.semiBold,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: Dimensions.paddingDefault),

            Row(
              children: [
                Expanded(
                  child: CustomTextFieldWidget(
                    hintText: 'house'.tr,
                    labelText: 'house_no'.tr,
                    controller: _houseController,
                    showBorder: true,
                  ),
                ),
                const SizedBox(width: Dimensions.paddingSmall),
                Expanded(
                  child: CustomTextFieldWidget(
                    hintText: 'floor'.tr,
                    labelText: 'floor'.tr,
                    controller: _floorController,
                    showBorder: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: Dimensions.paddingSmall),

            CustomTextFieldWidget(
              hintText: 'street_number'.tr,
              labelText: 'street_number'.tr,
              controller: _streetController,
              showBorder: true,
            ),

            if (showContactInputs) ...[
              const SizedBox(height: Dimensions.paddingSmall),
              CustomTextFieldWidget(
                hintText: 'contact_person_name'.tr,
                labelText: 'contact_person_name'.tr,
                controller: _nameController,
                showBorder: true,
              ),
              const SizedBox(height: Dimensions.paddingSmall),
              CustomTextFieldWidget(
                hintText: 'contact_person_number'.tr,
                labelText: 'contact_person_number'.tr,
                controller: _phoneController,
                inputType: TextInputType.phone,
                showBorder: true,
              ),
            ],

            const SizedBox(height: Dimensions.paddingLarge),
            CustomButtonWidget(
              buttonText: 'save_location'.tr,
              radius: Dimensions.radiusDefault,
              isLoading: _isSaving,
              onPressed: _saveAndContinue,
            ),
          ],
        ),
      ),
    );
  }
}
