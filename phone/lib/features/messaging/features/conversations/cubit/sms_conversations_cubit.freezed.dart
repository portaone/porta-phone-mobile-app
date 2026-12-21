// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'sms_conversations_cubit.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$SmsConversationsState {


/// Create a copy of SmsConversationsState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SmsConversationsStateCopyWith<SmsConversationsState> get copyWith => _$SmsConversationsStateCopyWithImpl<SmsConversationsState>(this as SmsConversationsState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as SmsConversationsState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SmsConversationsState&&const DeepCollectionEquality().equals(other.conversations, _this.conversations)&&const DeepCollectionEquality().equals(other.groups, _this.groups)&&const DeepCollectionEquality().equals(other.smsOutbox, _this.smsOutbox)&&const DeepCollectionEquality().equals(other.groupOutbox, _this.groupOutbox)&&(identical(other.initialising, _this.initialising) || other.initialising == _this.initialising)&&const DeepCollectionEquality().equals(other._items, _this._items)&&const DeepCollectionEquality().equals(other._drafts, _this._drafts));
}


@override
int get hashCode {
  final _this = this as SmsConversationsState;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.conversations),const DeepCollectionEquality().hash(_this.groups),const DeepCollectionEquality().hash(_this.smsOutbox),const DeepCollectionEquality().hash(_this.groupOutbox),_this.initialising,const DeepCollectionEquality().hash(_this._items),const DeepCollectionEquality().hash(_this._drafts));
}



}

/// @nodoc
abstract mixin class $SmsConversationsStateCopyWith<$Res>  {
  factory $SmsConversationsStateCopyWith(SmsConversationsState value, $Res Function(SmsConversationsState) _then) = _$SmsConversationsStateCopyWithImpl;
@useResult
$Res call({
 List<SmsListConversation> conversations, List<SmsListGroup> groups, List<SmsOutboxMessageEntry> smsOutbox, List<GroupMmsOutboxMessageEntry> groupOutbox, bool initialising
});




}
/// @nodoc
class _$SmsConversationsStateCopyWithImpl<$Res>
    implements $SmsConversationsStateCopyWith<$Res> {
  _$SmsConversationsStateCopyWithImpl(this._self, this._then);

  final SmsConversationsState _self;
  final $Res Function(SmsConversationsState) _then;

/// Create a copy of SmsConversationsState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? conversations = null,Object? groups = null,Object? smsOutbox = null,Object? groupOutbox = null,Object? initialising = null,}) {
  return _then(SmsConversationsState(
conversations: null == conversations ? _self.conversations : conversations // ignore: cast_nullable_to_non_nullable
as List<SmsListConversation>,groups: null == groups ? _self.groups : groups // ignore: cast_nullable_to_non_nullable
as List<SmsListGroup>,smsOutbox: null == smsOutbox ? _self.smsOutbox : smsOutbox // ignore: cast_nullable_to_non_nullable
as List<SmsOutboxMessageEntry>,groupOutbox: null == groupOutbox ? _self.groupOutbox : groupOutbox // ignore: cast_nullable_to_non_nullable
as List<GroupMmsOutboxMessageEntry>,initialising: null == initialising ? _self.initialising : initialising // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [SmsConversationsState].
extension SmsConversationsStatePatterns on SmsConversationsState {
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
