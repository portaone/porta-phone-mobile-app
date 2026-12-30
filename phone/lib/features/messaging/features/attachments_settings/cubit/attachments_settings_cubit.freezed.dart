// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'attachments_settings_cubit.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$AttachmentsSettingsState {


/// Create a copy of AttachmentsSettingsState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AttachmentsSettingsStateCopyWith<AttachmentsSettingsState> get copyWith => _$AttachmentsSettingsStateCopyWithImpl<AttachmentsSettingsState>(this as AttachmentsSettingsState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as AttachmentsSettingsState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AttachmentsSettingsState&&(identical(other.settings, _this.settings) || other.settings == _this.settings)&&(identical(other.cacheUsage, _this.cacheUsage) || other.cacheUsage == _this.cacheUsage)&&(identical(other.measuring, _this.measuring) || other.measuring == _this.measuring)&&(identical(other.measureFailed, _this.measureFailed) || other.measureFailed == _this.measureFailed)&&(identical(other.clearing, _this.clearing) || other.clearing == _this.clearing));
}


@override
int get hashCode {
  final _this = this as AttachmentsSettingsState;
  return Object.hash(runtimeType,_this.settings,_this.cacheUsage,_this.measuring,_this.measureFailed,_this.clearing);
}

@override
String toString() {
  final _this = this as AttachmentsSettingsState;
  return 'AttachmentsSettingsState(settings: ${_this.settings}, cacheUsage: ${_this.cacheUsage}, measuring: ${_this.measuring}, measureFailed: ${_this.measureFailed}, clearing: ${_this.clearing})';
}


}

/// @nodoc
abstract mixin class $AttachmentsSettingsStateCopyWith<$Res>  {
  factory $AttachmentsSettingsStateCopyWith(AttachmentsSettingsState value, $Res Function(AttachmentsSettingsState) _then) = _$AttachmentsSettingsStateCopyWithImpl;
@useResult
$Res call({
 AttachmentsSettings settings, AttachmentsCacheUsage? cacheUsage, bool measuring, bool measureFailed, bool clearing
});




}
/// @nodoc
class _$AttachmentsSettingsStateCopyWithImpl<$Res>
    implements $AttachmentsSettingsStateCopyWith<$Res> {
  _$AttachmentsSettingsStateCopyWithImpl(this._self, this._then);

  final AttachmentsSettingsState _self;
  final $Res Function(AttachmentsSettingsState) _then;

/// Create a copy of AttachmentsSettingsState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? settings = null,Object? cacheUsage = freezed,Object? measuring = null,Object? measureFailed = null,Object? clearing = null,}) {
  return _then(AttachmentsSettingsState(
settings: null == settings ? _self.settings : settings // ignore: cast_nullable_to_non_nullable
as AttachmentsSettings,cacheUsage: freezed == cacheUsage ? _self.cacheUsage : cacheUsage // ignore: cast_nullable_to_non_nullable
as AttachmentsCacheUsage?,measuring: null == measuring ? _self.measuring : measuring // ignore: cast_nullable_to_non_nullable
as bool,measureFailed: null == measureFailed ? _self.measureFailed : measureFailed // ignore: cast_nullable_to_non_nullable
as bool,clearing: null == clearing ? _self.clearing : clearing // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [AttachmentsSettingsState].
extension AttachmentsSettingsStatePatterns on AttachmentsSettingsState {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({required TResult orElse(),}){
final _that = this;
switch (_that) {
case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(){
final _that = this;
switch (_that) {
case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(){
final _that = this;
switch (_that) {
case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({required TResult orElse(),}) {final _that = this;
switch (_that) {
case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>() {final _that = this;
switch (_that) {
case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>() {final _that = this;
switch (_that) {
case _:
  return null;

}
}

}

// dart format on
