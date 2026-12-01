import 'dart:async';
import 'dart:convert';

import 'package:country_code_picker/country_code_picker.dart';
import 'package:stackfood_multivendor/api/api_checker.dart';
import 'package:stackfood_multivendor/common/models/restaurant_model.dart';
import 'package:stackfood_multivendor/common/widgets/custom_bottom_sheet_widget.dart';
import 'package:stackfood_multivendor/common/widgets/custom_snackbar_widget.dart';
import 'package:stackfood_multivendor/features/home/screens/home_screen.dart';
import 'package:stackfood_multivendor/features/location/domain/models/zone_response_model.dart';
import 'package:stackfood_multivendor/features/address/controllers/address_controller.dart';
import 'package:stackfood_multivendor/features/address/domain/models/address_model.dart';
import 'package:stackfood_multivendor/features/auth/controllers/auth_controller.dart';
import 'package:stackfood_multivendor/helper/auth_helper.dart';
import 'package:stackfood_multivendor/features/cart/controllers/cart_controller.dart';
import 'package:stackfood_multivendor/features/checkout/domain/models/checkout_summary_body_model.dart';
import 'package:stackfood_multivendor/features/checkout/domain/models/checkout_summary_model.dart';
import 'package:stackfood_multivendor/features/checkout/domain/models/delivery_coverage_model.dart';
import 'package:stackfood_multivendor/features/checkout/domain/models/distance_duration_model.dart';
import 'package:stackfood_multivendor/features/checkout/domain/models/offline_method_model.dart';
import 'package:stackfood_multivendor/features/checkout/domain/models/place_order_body_model.dart';
import 'package:stackfood_multivendor/features/checkout/domain/models/timeslote_model.dart';
import 'package:stackfood_multivendor/features/checkout/domain/services/checkout_service_interface.dart';
import 'package:stackfood_multivendor/features/checkout/widgets/order_successfull_dialog_widget.dart';
import 'package:stackfood_multivendor/features/checkout/widgets/partial_pay_dialog.dart';
import 'package:stackfood_multivendor/features/coupon/controllers/coupon_controller.dart';
import 'package:stackfood_multivendor/features/language/controllers/localization_controller.dart';
import 'package:stackfood_multivendor/features/loyalty/controllers/loyalty_controller.dart';
import 'package:stackfood_multivendor/features/profile/controllers/profile_controller.dart';
import 'package:stackfood_multivendor/features/restaurant/controllers/restaurant_controller.dart';
import 'package:stackfood_multivendor/features/splash/controllers/splash_controller.dart';
import 'package:stackfood_multivendor/features/splash/domain/models/config_model.dart';
import 'package:stackfood_multivendor/helper/address_helper.dart';
import 'package:stackfood_multivendor/helper/date_converter.dart';
import 'package:stackfood_multivendor/helper/responsive_helper.dart';
import 'package:stackfood_multivendor/helper/route_helper.dart';
import 'package:stackfood_multivendor/helper/razorpay_helper.dart';
import 'package:stackfood_multivendor/helper/splash_route_helper.dart';
import 'package:stackfood_multivendor/util/app_constants.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:stackfood_multivendor/features/location/controllers/location_controller.dart';

import 'package:get/get.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:universal_html/html.dart' as html;

class CheckoutController extends GetxController implements GetxService {
  final CheckoutServiceInterface checkoutServiceInterface;
  CheckoutController({required this.checkoutServiceInterface});

  AddressModel? _address;
  AddressModel? get address => _address;

  bool _isLiveLocationLoading = false;
  bool get isLiveLocationLoading => _isLiveLocationLoading;

  bool _isLiveAddress = false;
  bool get isLiveAddress => _isLiveAddress;

  bool isAddressInRestaurantZone(AddressModel? addressModel) {
    final int? restZoneId = _restaurant?.zoneId;
    if (addressModel == null) return false;
    if (restZoneId == null) {
      return (addressModel.zoneIds?.isNotEmpty ?? false) || (addressModel.zoneId != null && addressModel.zoneId! > 0);
    }
    if (addressModel.zoneIds != null && addressModel.zoneIds!.isNotEmpty) {
      return addressModel.zoneIds!.contains(restZoneId);
    }
    return addressModel.zoneId == restZoneId;
  }

  bool get hasSavedDeliveryAddress {
    if (_isLiveAddress || !LocationController.isSavedAddress(_address)) {
      return false;
    }
    final addressList = Get.find<AddressController>().addressList;
    if (addressList != null) {
      return addressList.any((a) => a.id == _address!.id);
    }
    return true;
  }

  AddressModel? findMatchingSavedAddress(AddressModel? referenceAddress, {double maxDistanceMeters = 400.0}) {
    final addressList = Get.find<AddressController>().addressList;
    if (addressList == null || addressList.isEmpty) return null;

    final double? refLat = double.tryParse(referenceAddress?.latitude ?? '');
    final double? refLng = double.tryParse(referenceAddress?.longitude ?? '');

    AddressModel? bestMatch;
    double bestDist = double.infinity;

    for (final addr in addressList) {
      if (!LocationController.isSavedAddress(addr)) continue;
      if (!isAddressInRestaurantZone(addr)) continue;
      if (refLat != null && refLng != null && addr.latitude != null && addr.longitude != null) {
        final lat = double.tryParse(addr.latitude!);
        final lng = double.tryParse(addr.longitude!);
        if (lat != null && lng != null) {
          final dist = Geolocator.distanceBetween(refLat, refLng, lat, lng);
          if (dist <= maxDistanceMeters && dist < bestDist) {
            bestDist = dist;
            bestMatch = addr;
          }
        }
      }
    }
    return bestMatch;
  }

  Restaurant? _restaurant;
  Restaurant? get restaurant => _restaurant;

  String _preferableTime = '';
  String get preferableTime => _preferableTime;

  List<OfflineMethodModel>? _offlineMethodList;
  List<OfflineMethodModel>? get offlineMethodList => _offlineMethodList;

  int _selectedOfflineBankIndex = 0;
  int get selectedOfflineBankIndex => _selectedOfflineBankIndex;

  bool _isPartialPay = false;
  bool get isPartialPay => _isPartialPay;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  bool _isDistanceLoading = false;
  bool get isDistanceLoading => _isDistanceLoading;

  int _selectedTips = 0;
  int get selectedTips => _selectedTips;

  double _tips = 0.0;
  double get tips => _tips;

  final TextEditingController couponController = TextEditingController();
  final TextEditingController noteController = TextEditingController();
  final TextEditingController tipController = TextEditingController(text: '0');
  String addressType = '';
  final TextEditingController addressController = TextEditingController();
  final TextEditingController streetNumberController = TextEditingController();
  final TextEditingController houseController = TextEditingController();
  final TextEditingController floorController = TextEditingController();
  final FocusNode streetNode = FocusNode();
  final FocusNode houseNode = FocusNode();
  final FocusNode floorNode = FocusNode();

  bool _customDateRestaurantClose = false;
  bool get customDateRestaurantClose => _customDateRestaurantClose;

  DateTime? _selectedCustomDate;
  DateTime? get selectedCustomDate => _selectedCustomDate;

  int? _mostDmTipAmount;
  int? get mostDmTipAmount => _mostDmTipAmount;

  String _orderType = 'delivery';
  String get orderType => _orderType;

  bool _subscriptionOrder = false;
  bool get subscriptionOrder => _subscriptionOrder;

  Map<String, DateTimeRange?> _subscriptionRangeByType = {'daily': null, 'weekly': null, 'monthly': null};
  DateTimeRange? get subscriptionRange => _subscriptionRangeByType[_subscriptionType];

  String? _subscriptionType = 'daily';
  String? get subscriptionType => _subscriptionType;

  int _subscriptionTypeIndex = 0;
  int get subscriptionTypeIndex => _subscriptionTypeIndex;

  Map<String, List<DateTime?>> _selectedDaysByType = {
    'daily': [null], 'weekly': List<DateTime?>.filled(7, null), 'monthly': List<DateTime?>.filled(31, null),
  };
  List<DateTime?> get selectedDays => _selectedDaysByType[_subscriptionType]!;

  double? _distance;
  double? get distance => _distance;

  int? _deliveryDurationInSecond;
  int? get deliveryDurationInSecond => _deliveryDurationInSecond;

  String? _distanceRequestKey;
  Future<DistanceDurationModel>? _distanceRequest;

  double? _extraCharge;
  double? get extraCharge => _extraCharge;

  double _viewTotalPrice = 0;
  double? get viewTotalPrice => _viewTotalPrice;

  int _paymentMethodIndex = -1;
  int get paymentMethodIndex => _paymentMethodIndex;

  List<TextEditingController> informationControllerList = [];

  List<FocusNode> informationFocusList = [];

  List<TimeSlotModel>? _timeSlots;
  List<TimeSlotModel>? get timeSlots => _timeSlots;

  List<TimeSlotModel>? _allTimeSlots;
  List<TimeSlotModel>? get allTimeSlots => _allTimeSlots;

  List<int>? _slotIndexList;
  List<int>? get slotIndexList => _slotIndexList;

  int _selectedDateSlot = 0;
  int get selectedDateSlot => _selectedDateSlot;

  int? _selectedTimeSlot = 0;
  int? get selectedTimeSlot => _selectedTimeSlot;

  final Map<String, ({int dateSlot, int? timeSlot, DateTime? customDate, String preferableTime})> _scheduleByOrderType = {};

  AddressModel? _guestAddress;
  AddressModel? get guestAddress => _guestAddress;

  bool _isDmTipSave = false;
  bool get isDmTipSave => _isDmTipSave;

  String? _digitalPaymentName;
  String? get digitalPaymentName => _digitalPaymentName;

  String? countryDialCode = Get.find<AuthController>().getUserCountryCode().isNotEmpty ? Get.find<AuthController>().getUserCountryCode()
      : CountryCode.fromCountryCode(Get.find<SplashController>().configModel!.country!).dialCode ?? Get.find<LocalizationController>().locale.countryCode;

  int _selectedInstruction = -1;
  int get selectedInstruction => _selectedInstruction;

  bool _canShowTimeSlot = false;
  bool get canShowTimeSlot => _canShowTimeSlot;

  bool _canShowTipsField = false;
  bool get canShowTipsField => _canShowTipsField;

  bool _isExpanded = true;
  bool get isExpanded => _isExpanded;

  bool _isLoadingUpdate = false;
  bool get isLoadingUpdate => _isLoadingUpdate;

  String? _estimateDineInTime;
  String? get estimateDineInTime => _estimateDineInTime;

  DateTime? _selectedDineInDate;
  DateTime? get selectedDineInDate => _selectedDineInDate;

  DateTime? _orderPlaceDineInDateTime;
  DateTime? get orderPlaceDineInDateTime => _orderPlaceDineInDateTime;

  double _exchangeAmount = 0;
  double get exchangeAmount => _exchangeAmount;

  bool _isFirstTime = true;
  bool get isFirstTime => _isFirstTime;

  bool _isCashBackFirstTime = true;
  bool get isCashBackFirstTime => _isCashBackFirstTime;

  CheckoutSummaryModel? _checkoutSummary;
  CheckoutSummaryModel? get checkoutSummary => _checkoutSummary;

  bool _isSummaryLoading = false;
  bool get isSummaryLoading => _isSummaryLoading;

  static const int _maxSummaryRetry = 2;
  String? _lastSummarySignature;
  String? _lastFailedSummarySignature;
  String? _reportedSummaryErrorSignature;
  int _summaryRequestId = 0;
  int _summaryRetryCount = 0;
  Timer? _summaryDebounce;

  double? get orderTax => _checkoutSummary?.tax?.taxAmount ?? 0.0;

  int? get taxIncluded => _checkoutSummary?.tax?.taxIncluded;

  SummaryDeliveryModel? get summaryDelivery => _checkoutSummary?.delivery;

  SummaryCashbackModel? get summaryCashback => _checkoutSummary?.cashback;

  SummaryProModel? get summaryPro => _checkoutSummary?.pro;

  double get surgeAmount => _checkoutSummary?.delivery?.surgeAmount ?? 0;

  SummarySurgeModel? get summarySurge => _checkoutSummary?.surge;

  String? get surgeCustomerNote {
    SummarySurgeModel? surge = _checkoutSummary?.surge;
    if(surge == null || surge.customerNoteStatus != 1) {
      return null;
    }
    String note = surge.customerNote?.trim() ?? '';
    return note.isEmpty ? null : note;
  }

  String? get freeDeliveryBy => _checkoutSummary?.delivery?.freeDeliveryBy;

  bool _showMoreDetails = false;
  bool get showMoreDetails => _showMoreDetails;

  bool _showChangeAmount = true;
  bool get showChangeAmount => _showChangeAmount;

  String? _saverDeliveryType = 'standard';
  String? get saverDeliveryType => _saverDeliveryType;

  ZoneData? _saverZoneData;
  ZoneData? get saverZoneData => _saverZoneData;

  DeliveryCoverageModel? _deliveryCoverageModel;
  DeliveryCoverageModel? get deliveryCoverageModel => _deliveryCoverageModel;

  List<CoverageAreaModel>? _coverageAreaList;
  List<CoverageAreaModel>? get coverageAreaList => _coverageAreaList;

  CoverageAreaModel? _selectedCoverageArea;
  CoverageAreaModel? get selectedCoverageArea => _selectedCoverageArea;

  bool _isCoverageLoading = false;
  bool get isCoverageLoading => _isCoverageLoading;

  String get deliveryChargeType => _deliveryCoverageModel?.deliveryChargeType
      ?? Get.find<SplashController>().configModel?.deliveryChargeType ?? '';

  bool get isZipCodeWiseDelivery => deliveryChargeType == AppConstants.zipCodeWiseDeliveryCharge;

  bool get isAreaWiseDelivery => deliveryChargeType == AppConstants.areaWiseDeliveryCharge;

  bool get isCoverageBasedDelivery => isZipCodeWiseDelivery || isAreaWiseDelivery;

  bool get needCoverageAreaSelection => isCoverageBasedDelivery && _orderType == 'delivery'
      && (_coverageAreaList?.isNotEmpty ?? false);

  ZoneData? _getRestaurantZoneData(Restaurant? restaurant) {
    try {
      return AddressHelper.getAddressFromSharedPref()?.zoneData?.firstWhere((zone) => zone.id == restaurant?.zoneId);
    } catch (_) {
      return null;
    }
  }

  DeliveryOptions? get selectedSaverDeliveryOption {
    if(_saverZoneData?.deliveryOptions == null) {
      return null;
    }
    for(final deliveryOption in _saverZoneData!.deliveryOptions!) {
      if(deliveryOption.deliveryType == _saverDeliveryType) {
        return deliveryOption;
      }
    }
    return null;
  }

  double getSaverDeliveryChargeAdjustment({DeliveryOptions? deliveryOption}) {
    if(deliveryOption == null) {
      return 0;
    }
    if(deliveryOption.extraCharge != null) {
      return deliveryOption.extraCharge!;
    }
    if(deliveryOption.reduceCharge != null) {
      return -deliveryOption.reduceCharge!;
    }
    return 0;
  }

  double? getCalculatedDeliveryCharge({
    required Restaurant? restaurant,
    required double orderAmount,
    bool returnDeliveryCharge = true,
    bool returnMaxCodOrderAmount = false,
  }) {
    final zoneData = _getRestaurantZoneData(restaurant);

    if(restaurant == null || zoneData == null || distance == null) {
      return null;
    }

    if(returnMaxCodOrderAmount) {
      return zoneData.maxCodOrderAmount;
    }

    double perKmCharge = restaurant.selfDeliverySystem == 1 ? restaurant.perKmShippingCharge!
        : zoneData.perKmShippingCharge ?? 0;

    double minimumCharge = restaurant.selfDeliverySystem == 1 ? restaurant.minimumShippingCharge!
        : zoneData.minimumShippingCharge ?? 0;

    double? maximumCharge = restaurant.selfDeliverySystem == 1 ? restaurant.maximumShippingCharge
        : zoneData.maximumShippingCharge;

    double deliveryCharge = distance! * perKmCharge;
    double charge = distance! * perKmCharge;

    if(deliveryCharge < minimumCharge) {
      deliveryCharge = minimumCharge;
      charge = minimumCharge;
    }

    if(restaurant.selfDeliverySystem == 0 && extraCharge != null){
      deliveryCharge = deliveryCharge + extraCharge!;
      charge = charge + extraCharge!;
    }
    if(maximumCharge != null && deliveryCharge > maximumCharge){
      deliveryCharge = maximumCharge;
      charge = maximumCharge;
    }

    if(restaurant.selfDeliverySystem == 0 && zoneData.increasedDeliveryFeeStatus == 1){
      deliveryCharge = deliveryCharge + (deliveryCharge * (zoneData.increasedDeliveryFee!/100));
      charge = charge + charge * (zoneData.increasedDeliveryFee!/100);
    }

    if(restaurant.selfDeliverySystem == 0 && _matchedBusinessSetupSpecificCriteria(orderAmount: orderAmount)) {
      deliveryCharge = 0;
      charge = 0;
    }

    if(restaurant.selfDeliverySystem == 1 && restaurant.freeDeliveryDistanceStatus! && restaurant.freeDeliveryDistanceValue! >= distance!){
      deliveryCharge = 0;
      charge = 0;
    }

    if(returnMaxCodOrderAmount) {
      return zoneData.maxCodOrderAmount;
    }

    return returnDeliveryCharge ? deliveryCharge : charge;
  }

  bool _matchedBusinessSetupSpecificCriteria({required double orderAmount}) {
    ConfigModel? configModel = Get.find<SplashController>().configModel;
    if(configModel?.adminFreeDelivery?.type == 'free_delivery_to_all_store') return true;

    final bool isSpecificCriteriaFreeDelivery = configModel?.adminFreeDelivery?.status == true
        && configModel?.adminFreeDelivery?.type == 'free_delivery_by_specific_criteria';
    final double freeDeliveryOver = configModel?.adminFreeDelivery?.freeDeliveryOver ?? 0;
    final double freeDeliveryDistance = configModel?.adminFreeDelivery?.freeDeliveryDistance ?? 0;
    final bool hasAmountCriteria = freeDeliveryOver > 0;
    final bool hasDistanceCriteria = freeDeliveryDistance > 0;
    final bool amountCriteriaMatched = hasAmountCriteria && orderAmount >= freeDeliveryOver;
    final bool distanceCriteriaMatched = hasDistanceCriteria && freeDeliveryDistance >= (distance ?? 0);
    final bool specificCriteriaMatched = isSpecificCriteriaFreeDelivery && (
        (hasAmountCriteria && hasDistanceCriteria && amountCriteriaMatched && distanceCriteriaMatched)
            || (hasAmountCriteria && !hasDistanceCriteria && amountCriteriaMatched)
            || (!hasAmountCriteria && hasDistanceCriteria && distanceCriteriaMatched)
    );

    return specificCriteriaMatched;
  }


  void setSaverDeliveryType(String type) {
    _saverDeliveryType = type;
    update();
  }

  void _setSaverDeliveryData() {
    _saverZoneData = null;
    for(final ZoneData zone in AddressHelper.getAddressFromSharedPref()?.zoneData ?? const []) {
      if(zone.id == restaurant?.zoneId) {
        _saverZoneData = zone;
        break;
      }
    }
    if(_saverZoneData?.additionalDeliveryOptionStatus ?? false) {
      _saverDeliveryType = _saverZoneData?.deliveryOptions?.first.deliveryType??'';
    }
  }

  void setShowChangeAmount(bool value){
    _showChangeAmount = value;
    update();
  }

  void setShowMoreDetails(bool value, {bool willUpdate = true}) {
    _showMoreDetails = value;
    if(willUpdate) {
      update();
    }
  }

  void updateFirstTime() {
    _isFirstTime = true;
    _resetCheckoutSummary();
    update();
  }

  void _resetCheckoutSummary() {
    _summaryDebounce?.cancel();
    _summaryRequestId++;
    _checkoutSummary = null;
    _lastSummarySignature = null;
    _lastFailedSummarySignature = null;
    _reportedSummaryErrorSignature = null;
    _summaryRetryCount = 0;
    _isSummaryLoading = false;
  }

  void setExchangeAmount(double value) {
    _exchangeAmount = value;
  }

  void setSelectedDineInDate(DateTime? date, {bool willUpdate = true}) {
    _estimateDineInTime = null;
    _selectedDineInDate = date;
    if(willUpdate) {
      update();
    }
  }

  void setOrderPlaceDineInDateTime(DateTime? value) {
    _orderPlaceDineInDateTime = value;
  }

  static const Duration _dineInPlacementBuffer = Duration(minutes: 1);

  void refreshPassedDineInScheduleTime() {
    final DateTime? picked = _orderPlaceDineInDateTime;
    if(_orderType != 'dine_in' || picked == null || !DateConverter.isToday(picked)) {
      return;
    }
    final String timeType = _restaurant?.dineInBookingDurationTimeFormat ?? 'min';
    if(timeType != 'min' && timeType != 'hour') {
      return;
    }
    final int duration = _restaurant?.dineInBookingDuration ?? 0;
    final DateTime now = DateTime.now();
    final DateTime earliest = now
        .add(_dineInPlacementBuffer)
        .add(timeType == 'hour' ? Duration(hours: duration) : Duration(minutes: duration));
    if(!picked.isBefore(earliest)) {
      return;
    }
    _orderPlaceDineInDateTime = earliest;

    debugPrint('===> DINE-IN SCHEDULE RE-STAMPED | picked: $picked | now: $now'
        ' | buffer: ${_dineInPlacementBuffer.inMinutes} min | extra time: $duration $timeType'
        ' | placing at: $_orderPlaceDineInDateTime');
  }

  void setEstimateDineInTime(String? value) {
    _estimateDineInTime = value;
    update();
  }

  void initDineInSetup() {
    _estimateDineInTime = null;
    _selectedDineInDate = null;
    _orderPlaceDineInDateTime = null;
  }

  void showTipsField(){
    _canShowTipsField = !_canShowTipsField;
    update();
  }

  void showHideTimeSlot(){
    _canShowTimeSlot = !_canShowTimeSlot;
    update();
  }

  void setInstruction(int index, {bool willUpdate = true}){
    _selectedInstruction = checkoutServiceInterface.selectInstruction(index, _selectedInstruction);
    if(willUpdate) {
      update();
    }
  }

  void setDateCloseRestaurant(bool status) {
    _customDateRestaurantClose = status;
    update();
  }

  void changeDigitalPaymentName(String name){
    _digitalPaymentName = name;
    update();
  }

  Future<bool> saveOfflineInfo(String data) async {
    _isLoading = true;
    update();
    bool success = await checkoutServiceInterface.saveOfflineInfo(data, Get.find<AuthController>().isLoggedIn() ? null : Get.find<AuthController>().getGuestId());
    if (success) {
      _isLoading = false;
      _guestAddress = null;
    }
    update();
    return success;
  }

  void setGuestAddress(AddressModel? address) {
    _guestAddress = address;
    update();
  }

  void expandedUpdate(bool status){
    _isExpanded = status;
    update();
  }

  void setPaymentMethod(int index, {bool willUpdate = true}) {
    _paymentMethodIndex = index;
    index == 0 ? _showChangeAmount = true : _showChangeAmount = false;

    if(willUpdate) update();
  }

  void selectOfflineBank(int index){
    _selectedOfflineBankIndex = index;
    update();
  }

  void changesMethod() {
    List<MethodInformations>? methodInformation = offlineMethodList![selectedOfflineBankIndex].methodInformations!;

    informationControllerList = checkoutServiceInterface.generateTextControllerList(methodInformation);
    informationFocusList = checkoutServiceInterface.generateFocusList(methodInformation);

    update();
  }

  Future<double?> getExtraCharge(double? distance) async {
    _extraCharge = await checkoutServiceInterface.getExtraCharge(distance);
    return _extraCharge;
  }

  Future<void> getDeliveryCoverageList({int? restaurantId}) async {
    _isCoverageLoading = true;

    _deliveryCoverageModel = await checkoutServiceInterface.getDeliveryCoverageList(
      restaurantId: restaurantId ?? _restaurant?.id,
    );
    _coverageAreaList = _deliveryCoverageModel?.data;

    _selectedCoverageArea = _resolveSelectedCoverageArea();

    _isCoverageLoading = false;
    update();
  }

  void setSelectedCoverageArea(CoverageAreaModel? coverageArea, {bool notify = true}) {
    _selectedCoverageArea = coverageArea;
    if(notify) {
      update();
    }
  }

  CoverageAreaModel? _resolveSelectedCoverageArea() {
    if(_selectedCoverageArea == null || _coverageAreaList == null || _coverageAreaList!.isEmpty) {
      return null;
    }
    try {
      return _coverageAreaList!.firstWhere((area) => area.id == _selectedCoverageArea!.id);
    } catch (_) {
      return null;
    }
  }

  void setTotalAmount(double amount){
    _viewTotalPrice = amount;
  }

  Future<void> setRestaurantDetails({int? restaurantId}) async {
    if(Get.find<RestaurantController>().restaurant == null) {
      await Get.find<RestaurantController>().getRestaurantDetails(Restaurant(id: restaurantId));
    }
    _restaurant = Get.find<RestaurantController>().restaurant;
    _setSaverDeliveryData();
    Future.delayed(const Duration(milliseconds: 600), () => update());
  }

  Future<void> initCheckoutData(int? restaurantID) async {
    Get.find<CouponController>().removeCouponData(false);

    // Clear invalid sentinel address if previously cached
    if (_address != null && !LocationController.isValidAddress(_address)) {
      _address = null;
    }

    // Seed valid active address immediately so distance and checkout UI render without delay
    AddressModel? initialAddress = _address ?? AddressHelper.getAddressFromSharedPref();
    if (initialAddress != null && LocationController.isValidAddress(initialAddress)) {
      final matchedSaved = (AuthHelper.isLoggedIn() && !AuthHelper.isGuestLoggedIn())
          ? findMatchingSavedAddress(initialAddress)
          : null;
      insertAddresses(
        matchedSaved ?? initialAddress,
        notify: false,
        isLive: matchedSaved == null && !LocationController.isSavedAddress(initialAddress),
      );
    }

    await Get.find<RestaurantController>().getRestaurantDetails(Restaurant(id: restaurantID));
    Restaurant? rest = Get.find<RestaurantController>().restaurant;
    if (rest != null) {
      initializeTimeSlot(rest);
      getDistanceFromRestaurant(rest);
    }

    // Only query live location if no valid address exists yet, with a strict non-blocking timeout
    if (_address == null || !LocationController.isValidAddress(_address)) {
      await initLiveAddress(force: false);
    }
  }

  void getDistanceFromRestaurant(Restaurant? restaurant) {
    if(restaurant?.latitude == null || restaurant?.longitude == null) {
      return;
    }
    AddressModel? address = _address ?? AddressHelper.getAddressFromSharedPref();

    if(address?.latitude != null && address?.longitude != null) {
      double? lat = double.tryParse(address!.latitude!);
      double? lng = double.tryParse(address.longitude!);
      double? restLat = double.tryParse(restaurant!.latitude!);
      double? restLng = double.tryParse(restaurant.longitude!);
      if(lat != null && lng != null && restLat != null && restLng != null) {
        getDistanceInKM(LatLng(lat, lng), LatLng(restLat, restLng));
      }
    }
  }

  Future<void> initLiveAddress({bool force = false}) async {
    if (_address != null && !force) {
      return;
    }
    _isLiveLocationLoading = true;
    update();
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.whileInUse || permission == LocationPermission.always) {
        AddressModel liveAddress = await Get.find<LocationController>()
            .getCurrentLocation(true, notify: false)
            .timeout(const Duration(seconds: 4), onTimeout: () {
          return AddressHelper.getAddressFromSharedPref() ?? AddressModel();
        });
        if (LocationController.isValidAddress(liveAddress)) {
          final matchedSaved = (AuthHelper.isLoggedIn() && !AuthHelper.isGuestLoggedIn())
              ? findMatchingSavedAddress(liveAddress)
              : null;
          if (matchedSaved != null) {
            _isLiveAddress = false;
            insertAddresses(matchedSaved, notify: true, isLive: false);
            await AddressHelper.saveAddressInSharedPref(matchedSaved);
          } else {
            _isLiveAddress = true;
            insertAddresses(liveAddress, notify: true, isLive: true);
            await AddressHelper.saveAddressInSharedPref(liveAddress);
          }
          _isLiveLocationLoading = false;
          update();
          return;
        }
      }
    } catch (e) {
      debugPrint('[Checkout] Failed to get live location: $e');
    }

    _isLiveLocationLoading = false;
    if (_address == null) {
      AddressModel? fallback = AddressHelper.getAddressFromSharedPref();
      if (fallback != null) {
        _isLiveAddress = false;
        insertAddresses(fallback, notify: true, isLive: false);
      }
    }
    update();
  }

  bool isRestaurantClosed(DateTime dateTime, bool active, List<Schedules>? schedules, {int? customDateDuration}) {
    return Get.find<RestaurantController>().isRestaurantClosed(dateTime, active, schedules);
  }

  Future<void> getDmTipMostTapped() async {
    _mostDmTipAmount = await checkoutServiceInterface.getDmTipMostTapped();
    update();
  }

  void setPreferenceTimeForView(String time, bool instanceOrder, {bool isUpdate = true}){
    _preferableTime = checkoutServiceInterface.setPreferenceTimeForView(time, instanceOrder);
    if(isUpdate) {
      update();
    }
  }

  void setCustomDate(DateTime? date, bool instanceOrder, {bool canUpdate = true}) {
    _selectedCustomDate = date;

    if(canUpdate) {
      update();
    }
  }

  Future<void> getOfflineMethodList() async {
    _offlineMethodList = await checkoutServiceInterface.getOfflineMethodList();
    update();
  }

  void changePartialPayment({bool isUpdate = true}){
    _isPartialPay = !_isPartialPay;
    if(isUpdate) {
      update();
    }
  }

  void stopLoader({bool isUpdate = true}) {
    _isLoading = false;
    if(isUpdate) {
      update();
    }
  }

  void updateTimeSlot(int? index, bool instanceOrder, {bool notify = true}) {
    if(!instanceOrder) {
      if(index == 0) {
        if(notify) {
          showCustomSnackBar('instance_order_is_not_active'.tr);
        }
      } else {
        _selectedTimeSlot = index;
      }
    } else {
      _selectedTimeSlot = index;
    }
    if(notify) {
      update();
    }
  }

  void updateTips(int index, {bool notify = true}) {
    _selectedTips = index;
    _tips = checkoutServiceInterface.updateTips(index, _selectedTips);

    if(notify) {
      update();
    }
  }

  Future<void> addTips(double tips, {bool notify = true}) async {
    _tips = tips;
    if(notify) {
      update();
    }
  }

  void setOrderType(String type, {bool notify = true}) {
    if(_orderType != type) {
      _scheduleByOrderType[_orderType] = (
        dateSlot: _selectedDateSlot, timeSlot: _selectedTimeSlot,
        customDate: _selectedCustomDate, preferableTime: _preferableTime,
      );
      final saved = _scheduleByOrderType[type];
      _selectedDateSlot = saved?.dateSlot ?? 0;
      _selectedTimeSlot = saved?.timeSlot ?? 0;
      _selectedCustomDate = saved?.customDate;
      _preferableTime = saved?.preferableTime ?? '';
    }
    _orderType = type;
    if(type == 'dine_in') {
      if(_restaurant != null) {
        final today = DateTime.now();
        final isClosed = isRestaurantClosed(today, _restaurant!.active!, _restaurant!.schedules);
        if(!isClosed) {
          _selectedDineInDate = today;
          updateDateSlot(today, true);
        }
      }
    } else {
      _selectedDineInDate = null;
      _estimateDineInTime = null;
      _orderPlaceDineInDateTime = null;
    }
    if(notify) {
      update();
    }
  }

  void setSubscription(bool isSubscribed) {
    _subscriptionOrder = isSubscribed;
    _orderType = 'delivery';
    update();
  }

  void setSubscriptionRange(DateTimeRange range, {bool notify = true}) {
    _subscriptionRangeByType[_subscriptionType ?? 'daily'] = range;
    if(notify) {
      update();
    }
  }

  void setSubscriptionType(String? type, int index) {
    _subscriptionType = type;
    _subscriptionTypeIndex = index;
    update();
  }

  void addDay(int index, TimeOfDay? time, {bool notify = true}) {
    final days = _selectedDaysByType[_subscriptionType ?? 'daily']!;
    if(time != null) {
      days[index] = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day, time.hour, time.minute);
    }else {
      days[index] = null;
    }
    if(notify) {
      update();
    }
  }

  Future<bool> checkBalanceStatus(double totalPrice, {double discount = 0, double extraCharge = 0}) async {
    totalPrice = (totalPrice - discount) + extraCharge;
    if(isPartialPay){
      changePartialPayment();
    }
    setPaymentMethod(-1);
    debugPrint('--total : $totalPrice , compare balance : ${Get.find<ProfileController>().userInfoModel!.walletBalance! < totalPrice}');
    if((Get.find<ProfileController>().userInfoModel!.walletBalance! < totalPrice) && (Get.find<ProfileController>().userInfoModel!.walletBalance! != 0.0)){
      showCustomBottomSheet(child: PartialPayDialog(isPartialPay: true, totalPrice: totalPrice));
    }else{
      showCustomBottomSheet(child: PartialPayDialog(isPartialPay: false, totalPrice: totalPrice));
    }

    update();
    return true;
  }

  void insertAddresses(AddressModel? addressModel, {bool notify = false, bool? isLive}){
    bool addressChanged = _address?.id != addressModel?.id || _address?.latitude != addressModel?.latitude
        || _address?.longitude != addressModel?.longitude;

    _address = addressModel;
    if(isLive != null) {
      _isLiveAddress = isLive;
    } else if(_address != null && (_address?.id != null && _address!.id! > 0)) {
      _isLiveAddress = false;
    }

    addressType = _address?.addressType ?? '';
    addressController.text = _address?.address ?? '';
    streetNumberController.text = _address?.road ?? '';
    houseController.text = _address?.house ?? '';
    floorController.text = _address?.floor ?? '';

    if(addressChanged) {
      _selectedCoverageArea = null;
    }

    if(restaurant?.latitude != null && restaurant?.longitude != null && _address?.latitude != null && _address?.longitude != null) {
      double? lat = double.tryParse(_address!.latitude!);
      double? lng = double.tryParse(_address!.longitude!);
      double? restLat = double.tryParse(restaurant!.latitude!);
      double? restLng = double.tryParse(restaurant!.longitude!);
      if(lat != null && lng != null && restLat != null && restLng != null) {
        getDistanceInKM(LatLng(lat, lng), LatLng(restLat, restLng));
      }
    }

    if(notify) update();
  }

  Future<void> initializeTimeSlot(Restaurant restaurant) async {
    _timeSlots = await checkoutServiceInterface.initializeTimeSlot(restaurant, Get.find<SplashController>().configModel!.scheduleOrderSlotDuration);
    _allTimeSlots = await checkoutServiceInterface.initializeTimeSlot(restaurant, Get.find<SplashController>().configModel!.scheduleOrderSlotDuration);

    _validateSlot(_allTimeSlots!, DateTime.now(), notify: false);
  }

  void updateDateSlot(DateTime date, bool instanceOrder) {
    if(!instanceOrder && _selectedTimeSlot == 0) {
      _selectedTimeSlot = 1;
    }
    if(_allTimeSlots != null) {
      _validateSlot(_allTimeSlots!, date);
    }
    update();
  }

  bool get hasPickedSchedule => _selectedDateSlot != 0 || (_selectedTimeSlot ?? 0) != 0 || _preferableTime.isNotEmpty;

  void resetScheduleToInstant({bool notify = true}) {
    _selectedDateSlot = 0;
    _selectedTimeSlot = 0;
    _selectedCustomDate = null;
    _preferableTime = '';
    _scheduleByOrderType.remove(_orderType);
    if(notify) {
      update();
    }
  }

  void updateDateSlotIndex(int index) {
    _selectedDateSlot = index;
    update();
  }

  void _validateSlot(List<TimeSlotModel> slots, DateTime date, {bool notify = true}) {
    _timeSlots = checkoutServiceInterface.validateTimeSlot(slots, date);
    _slotIndexList = checkoutServiceInterface.validateSlotIndexes(slots, date);

    if(notify) {
      update();
    }
  }

  Future<double?> getDistanceInKM(LatLng originLatLng, LatLng destinationLatLng, {bool isDuration = false, bool isRiding = false, bool fromDashboard = false}) async {
    _isDistanceLoading = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => update());

    DistanceDurationModel distanceDuration = await _requestDistanceAndDuration(originLatLng, destinationLatLng);
    _deliveryDurationInSecond = distanceDuration.durationInSecond;
    _distance = isDuration ? (distanceDuration.durationInHour ?? -1) : distanceDuration.distanceInKm;

    if(kDebugMode) {
      debugPrint('[delivery] distance=$_distance km  isDuration=$isDuration  '
          'source=${distanceDuration.isFallback ? 'GEOLOCATOR FALLBACK (distance api failed)' : 'distance api'}  '
          'origin=${originLatLng.latitude},${originLatLng.longitude}  destination=${destinationLatLng.latitude},${destinationLatLng.longitude}');
    }

    if(!fromDashboard) {
      await getExtraCharge(_distance);
    }
    _isDistanceLoading = false;
    WidgetsBinding.instance.addPostFrameCallback((_) => update());
    return _distance;
  }

  Future<DistanceDurationModel> _requestDistanceAndDuration(LatLng originLatLng, LatLng destinationLatLng) async {
    final String requestKey = '${originLatLng.latitude},${originLatLng.longitude}|${destinationLatLng.latitude},${destinationLatLng.longitude}';

    if(_distanceRequest == null || requestKey != _distanceRequestKey) {
      _distanceRequestKey = requestKey;
      _distanceRequest = checkoutServiceInterface.getDistanceAndDuration(originLatLng, destinationLatLng);
    }

    try {
      DistanceDurationModel distanceDuration = await _distanceRequest!;
      if(distanceDuration.isFallback) {
        _clearDistanceRequest();
      }
      return distanceDuration;
    } catch (_) {
      _clearDistanceRequest();
      rethrow;
    }
  }

  void _clearDistanceRequest() {
    _distanceRequestKey = null;
    _distanceRequest = null;
  }

  Future<String> placeOrder(PlaceOrderBodyModel placeOrderBody, int? zoneID, double amount, double? maximumCodOrderAmount, bool fromCart,
      bool isCashOnDeliveryActive, {bool isOfflinePay = false, int? restaurantId, double proDiscount = 0}) async {
    print("############order place order : $proDiscount");

    _isLoading = true;
    update();
    String orderID = '';
    Response response = await checkoutServiceInterface.placeOrder(placeOrderBody);
    _isLoading = false;
    if (response.statusCode == 200) {
      String? message = response.body['message'];
      orderID = response.body['order_id'].toString();
      noteController.clear();

      bool isSettledImmediately = ((paymentMethodIndex == 0 || paymentMethodIndex == 1 || placeOrderBody.paymentId != null) && !isPartialPay) || (paymentMethodIndex == 0 && isPartialPay);
      if(isSettledImmediately) {
        Response notificationResponse = await checkoutServiceInterface.sendNotificationRequest(orderID, Get.find<AuthController>().isLoggedIn() ? null : Get.find<AuthController>().getGuestId());
        bool reloadHome = notificationResponse.body != null && notificationResponse.body['reload_home'] == true;

        if(reloadHome) {
          await HomeScreen.loadData(true);
        }
      }
      Get.find<CartController>().getCartBundleList().then((_){});

      if(!isOfflinePay) {
        _callback(true, message, orderID, zoneID, amount, maximumCodOrderAmount, fromCart, isCashOnDeliveryActive, placeOrderBody.contactPersonNumber, placeOrderBody.orderType == 'dine_in', placeOrderBody.orderType == 'delivery', proDiscount: proDiscount, isPrePaidDigital: placeOrderBody.paymentId != null);
      } else {
        Get.find<CartController>().getCartDataOnline(restaurantId!);
      }

      customLog('-------- Order placed successfully $orderID ----------');

    } else {
      if(!isOfflinePay){
        _callback(false, response.statusText, '-1', zoneID, amount, maximumCodOrderAmount, fromCart, isCashOnDeliveryActive, placeOrderBody.contactPersonNumber, placeOrderBody.orderType == 'dine_in' , placeOrderBody.orderType == 'delivery', isPrePaidDigital: placeOrderBody.paymentId != null);
      }else{
        showCustomSnackBar(response.statusText);
      }
    }
    update();
    return orderID;
  }

  Future<void> sendNotificationRequest(String orderId, String? guestId) async {
    try {
      await checkoutServiceInterface.sendNotificationRequest(orderId, guestId);
    } catch (e) {
      debugPrint('Error sending order notification: $e');
    }
  }

  void _callback(bool isSuccess, String? message, String orderID, int? zoneID, double amount, double? maximumCodOrderAmount, bool fromCart, bool isCashOnDeliveryActive,
      String? contactNumber, bool isDineInOrder, bool isDeliveryOrder, {double proDiscount = 0, bool isPrePaidDigital = false}) async {
    if(isSuccess) {
      RazorpayHelper.closePrePaymentDialogIfOpen();
      if(fromCart) {
      }
      setGuestAddress(null);
      stopLoader();
      bool isFullPaidByCashOrWallet = (paymentMethodIndex == 0 || paymentMethodIndex == 1) && !isPartialPay;
      bool isPartialPaidWithCod = paymentMethodIndex == 0 && isPartialPay;
      bool isPrePaidOnline = isPrePaidDigital;

      if(isFullPaidByCashOrWallet || isPartialPaidWithCod || isPrePaidOnline) {
        double total = ((amount / 100) * Get.find<SplashController>().configModel!.loyaltyPointItemPurchasePoint!);
        Get.find<LoyaltyController>().saveEarningPoint(total.toStringAsFixed(0));
        if(isDineInOrder) {
          Get.offNamed(RouteHelper.getOrderDetailsRoute(int.parse(orderID), fromDineIn: true, contactNumber: contactNumber));
        } else if(ResponsiveHelper.isDesktop(Get.context)) {
          Get.offNamed(RouteHelper.getInitialRoute());
          Future.delayed(const Duration(seconds: 2) , () => Get.dialog(Center(child: SizedBox(height: 350, width : 500, child: OrderSuccessfulDialogWidget(orderID: orderID, contactNumber: contactNumber, isDeliveryOrder: isDeliveryOrder, proDiscount: proDiscount,)))));
        } else {
          Get.offNamed(RouteHelper.getOrderSuccessRoute(orderID, 'success', amount, contactNumber, isDeliveryOrder: isDeliveryOrder, proDiscount: proDiscount));
        }

      }else {
        double payableOnlineAmount = isPartialPay
            ? (amount - (Get.find<ProfileController>().userInfoModel?.walletBalance ?? 0))
            : amount;
        if (payableOnlineAmount < 0) payableOnlineAmount = 0;

        if(GetPlatform.isWeb) {
          await Get.find<AuthController>().saveGuestNumber(contactNumber ?? '');
          String? hostname = html.window.location.hostname;
          String protocol = html.window.location.protocol;
          String selectedUrl = '${AppConstants.baseUrl}/payment-mobile?order_id=$orderID&customer_id=${Get.find<ProfileController>().userInfoModel?.id ?? Get.find<AuthController>().getGuestId()}'
              '&payment_method=$digitalPaymentName&payment_platform=web&&callback=$protocol//$hostname${RouteHelper.orderSuccess}?id=$orderID&amount=$payableOnlineAmount&pro_discount=$proDiscount&status=';
          html.window.open(selectedUrl,"_self");
        } else {
          String customerName = '${Get.find<ProfileController>().userInfoModel?.fName ?? ''} ${Get.find<ProfileController>().userInfoModel?.lName ?? ''}'.trim();
          String email = Get.find<ProfileController>().userInfoModel?.email ?? '';
          RazorpayHelper.openCheckout(
            orderId: orderID,
            amount: payableOnlineAmount,
            contactNumber: contactNumber ?? Get.find<ProfileController>().userInfoModel?.phone ?? '',
            email: email,
            customerName: customerName,
            isDeliveryOrder: isDeliveryOrder,
            proDiscount: proDiscount,
            maxCodOrderAmount: maximumCodOrderAmount,
          );
        }
      }
      clearPrevData();
      updateTips(0);
      Get.find<CouponController>().removeCouponData(false);
    }else {
      showCustomSnackBar(message);
    }
  }

  void clearPrevData() {
    _distance = null;
    _deliveryDurationInSecond = null;
    _clearDistanceRequest();
    _paymentMethodIndex = -1;
    _selectedDateSlot = 0;
    _selectedTimeSlot = 0;
    _scheduleByOrderType.clear();
    _subscriptionOrder = false;
    _selectedDaysByType = {'daily': [null], 'weekly': List<DateTime?>.filled(7, null), 'monthly': List<DateTime?>.filled(31, null)};
    _subscriptionType = 'daily';
    _subscriptionTypeIndex = 0;
    _subscriptionRangeByType = {'daily': null, 'weekly': null, 'monthly': null};
    _isDmTipSave = false;
    _isCashBackFirstTime = true;
    _selectedCoverageArea = null;
    _resetCheckoutSummary();
  }

  void toggleDmTipSave() {
    _isDmTipSave = !_isDmTipSave;
    update();
  }

  Future<bool> updateOfflineInfo(String data) async {
    _isLoadingUpdate = true;
    update();
    bool success = await checkoutServiceInterface.updateOfflineInfo(data, Get.find<AuthController>().isLoggedIn() ? null : Get.find<AuthController>().getGuestId());
    if (success) {
      _isLoadingUpdate = false;
    }
    update();
    return success;
  }

  Future<bool> checkRestaurantValidation({required Map<String, dynamic> data}) async {
    _isLoading = true;
    update();
    bool success = await checkoutServiceInterface.checkRestaurantValidation(data: data, guestId: Get.find<AuthController>().isLoggedIn() ? null : Get.find<AuthController>().getGuestId());
    _isLoading = false;
    update();
    return success;
  }

  void saveDmTipIndex(String i){
    checkoutServiceInterface.saveDmTipIndex(i);
  }

  String getDmTipIndex() {
    return checkoutServiceInterface.getDmTipIndex();
  }

  void updateCheckoutSummary({required int? restaurantId, required double orderAmount}) {
    if(restaurantId == null || _distance == null || _distance == -1) {
      if(kDebugMode) {
        debugPrint('[delivery] summary SKIPPED - restaurantId=$restaurantId distance=$_distance');
      }
      return;
    }

    AddressModel? address = _address ?? AddressHelper.getAddressFromSharedPref();

    CheckoutSummaryBodyModel summaryBody = CheckoutSummaryBodyModel(
      restaurantId: restaurantId, orderAmount: orderAmount, orderType: _orderType, distance: _distance,
      latitude: address?.latitude, longitude: address?.longitude,
      zipCodeId: needCoverageAreaSelection && isZipCodeWiseDelivery ? _selectedCoverageArea?.id : null,
      areaId: needCoverageAreaSelection && isAreaWiseDelivery ? _selectedCoverageArea?.id : null,
    );

    String signature = jsonEncode(summaryBody.toJson());
    if(signature == _lastSummarySignature) {
      if(kDebugMode && _checkoutSummary == null) {
        debugPrint('[delivery] summary LATCHED - payload already tried and failed, no further request will be sent. '
            'retries=$_summaryRetryCount/$_maxSummaryRetry  payload=$signature');
      }
      return;
    }
    if(signature != _lastFailedSummarySignature) {
      _summaryRetryCount = 0;
    }
    _lastSummarySignature = signature;

    _summaryDebounce?.cancel();
    if(_checkoutSummary == null) {
      _getCheckoutSummary(summaryBody);
    } else {
      _summaryDebounce = Timer(const Duration(milliseconds: 300), () => _getCheckoutSummary(summaryBody));
    }
  }

  Future<void> _getCheckoutSummary(CheckoutSummaryBodyModel summaryBody) async {
    int requestId = ++_summaryRequestId;
    _isSummaryLoading = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => update());

    Response response = await checkoutServiceInterface.getCheckoutSummary(
      summaryBody, guestId: Get.find<AuthController>().isLoggedIn() ? null : Get.find<AuthController>().getGuestId(),
    );

    if(requestId != _summaryRequestId) {
      return;
    }

    _isFirstTime = false;
    if(kDebugMode) {
      final dynamic delivery = (response.body is Map) ? response.body['delivery'] : null;
      debugPrint('[delivery] summary RESPONSE status=${response.statusCode}  sent distance=${summaryBody.distance} orderType=${summaryBody.orderType}');
      debugPrint('[delivery] summary delivery block => ${delivery ?? 'NOT IN RESPONSE'}');
      if(response.statusCode != 200) {
        debugPrint('[delivery] summary ERROR body => ${response.body}');
        debugPrint('[delivery] summary ERROR statusText => ${response.statusText}');
      }
    }
    if(response.statusCode == 200 && response.body is Map) {
      _checkoutSummary = CheckoutSummaryModel.fromJson(response.body);
      if(kDebugMode) {
        debugPrint('[delivery] parsed deliveryCharge=${_checkoutSummary?.delivery?.deliveryCharge}  '
            'original=${_checkoutSummary?.delivery?.originalDeliveryCharge}  base=${_checkoutSummary?.delivery?.baseDeliveryCharge}  '
            'surge=${_checkoutSummary?.delivery?.surgeAmount}  freeDeliveryBy=${_checkoutSummary?.delivery?.freeDeliveryBy}');
      }
      _summaryRetryCount = 0;
      _lastFailedSummarySignature = null;
      _reportedSummaryErrorSignature = null;
    } else {
      String? failedSignature = _lastSummarySignature;
      _lastFailedSummarySignature = failedSignature;
      if(_summaryRetryCount < _maxSummaryRetry) {
        _summaryRetryCount++;
        _lastSummarySignature = null;
      }
      if(_checkoutSummary == null && _reportedSummaryErrorSignature != failedSignature) {
        _reportedSummaryErrorSignature = failedSignature;
        ApiChecker.checkApi(response);
      }
    }
    _isSummaryLoading = false;
    WidgetsBinding.instance.addPostFrameCallback((_) => update());
  }

  void makeFalseCashBackFirstTime() {
    _isCashBackFirstTime = false;
  }

  @override
  void onClose() {
    _summaryDebounce?.cancel();
    super.onClose();
  }

}
