// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'conversation_media_cubit.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ConversationMediaTabState {


/// Create a copy of ConversationMediaTabState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ConversationMediaTabStateCopyWith<ConversationMediaTabState> get copyWith => _$ConversationMediaTabStateCopyWithImpl<ConversationMediaTabState>(this as ConversationMediaTabState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ConversationMediaTabState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ConversationMediaTabState&&(identical(other.status, _this.status) || other.status == _this.status)&&const DeepCollectionEquality().equals(other.items, _this.items)&&(identical(other.fetchingMore, _this.fetchingMore) || other.fetchingMore == _this.fetchingMore)&&(identical(other.moreFailed, _this.moreFailed) || other.moreFailed == _this.moreFailed)&&(identical(other.endReached, _this.endReached) || other.endReached == _this.endReached));
}


@override
int get hashCode {
  final _this = this as ConversationMediaTabState;
  return Object.hash(runtimeType,_this.status,const DeepCollectionEquality().hash(_this.items),_this.fetchingMore,_this.moreFailed,_this.endReached);
}

@override
String toString() {
  final _this = this as ConversationMediaTabState;
  return 'ConversationMediaTabState(status: ${_this.status}, items: ${_this.items}, fetchingMore: ${_this.fetchingMore}, moreFailed: ${_this.moreFailed}, endReached: ${_this.endReached})';
}


}

/// @nodoc
abstract mixin class $ConversationMediaTabStateCopyWith<$Res>  {
  factory $ConversationMediaTabStateCopyWith(ConversationMediaTabState value, $Res Function(ConversationMediaTabState) _then) = _$ConversationMediaTabStateCopyWithImpl;
@useResult
$Res call({
 ConversationMediaStatus status, List<ConversationAttachment> items, bool fetchingMore, bool moreFailed, bool endReached
});




}
/// @nodoc
class _$ConversationMediaTabStateCopyWithImpl<$Res>
    implements $ConversationMediaTabStateCopyWith<$Res> {
  _$ConversationMediaTabStateCopyWithImpl(this._self, this._then);

  final ConversationMediaTabState _self;
  final $Res Function(ConversationMediaTabState) _then;

/// Create a copy of ConversationMediaTabState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? status = null,Object? items = null,Object? fetchingMore = null,Object? moreFailed = null,Object? endReached = null,}) {
  return _then(ConversationMediaTabState(
status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as ConversationMediaStatus,items: null == items ? _self.items : items // ignore: cast_nullable_to_non_nullable
as List<ConversationAttachment>,fetchingMore: null == fetchingMore ? _self.fetchingMore : fetchingMore // ignore: cast_nullable_to_non_nullable
as bool,moreFailed: null == moreFailed ? _self.moreFailed : moreFailed // ignore: cast_nullable_to_non_nullable
as bool,endReached: null == endReached ? _self.endReached : endReached // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [ConversationMediaTabState].
extension ConversationMediaTabStatePatterns on ConversationMediaTabState {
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

/// @nodoc
mixin _$ConversationMediaState {


/// Create a copy of ConversationMediaState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ConversationMediaStateCopyWith<ConversationMediaState> get copyWith => _$ConversationMediaStateCopyWithImpl<ConversationMediaState>(this as ConversationMediaState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ConversationMediaState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ConversationMediaState&&(identical(other.media, _this.media) || other.media == _this.media)&&(identical(other.files, _this.files) || other.files == _this.files));
}


@override
int get hashCode {
  final _this = this as ConversationMediaState;
  return Object.hash(runtimeType,_this.media,_this.files);
}

@override
String toString() {
  final _this = this as ConversationMediaState;
  return 'ConversationMediaState(media: ${_this.media}, files: ${_this.files})';
}


}

/// @nodoc
abstract mixin class $ConversationMediaStateCopyWith<$Res>  {
  factory $ConversationMediaStateCopyWith(ConversationMediaState value, $Res Function(ConversationMediaState) _then) = _$ConversationMediaStateCopyWithImpl;
@useResult
$Res call({
 ConversationMediaTabState media, ConversationMediaTabState files
});




}
/// @nodoc
class _$ConversationMediaStateCopyWithImpl<$Res>
    implements $ConversationMediaStateCopyWith<$Res> {
  _$ConversationMediaStateCopyWithImpl(this._self, this._then);

  final ConversationMediaState _self;
  final $Res Function(ConversationMediaState) _then;

/// Create a copy of ConversationMediaState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? media = null,Object? files = null,}) {
  return _then(ConversationMediaState(
media: null == media ? _self.media : media // ignore: cast_nullable_to_non_nullable
as ConversationMediaTabState,files: null == files ? _self.files : files // ignore: cast_nullable_to_non_nullable
as ConversationMediaTabState,
  ));
}

}


/// Adds pattern-matching-related methods to [ConversationMediaState].
extension ConversationMediaStatePatterns on ConversationMediaState {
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
