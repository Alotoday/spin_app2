class SystemConfigDTO {
  final String adIdAndroid;
  final String adIdIos;
  final int adInterval;
  final int adWaitingTime;
  final int initPoint;
  final String primaryColor;
  final String defaultLanguage;
  final String theme;

  SystemConfigDTO({
    required this.adIdAndroid,
    required this.adIdIos,
    required this.adInterval,
    required this.adWaitingTime,
    required this.initPoint,
    required this.primaryColor,
    required this.defaultLanguage,
    required this.theme,
  });
}
