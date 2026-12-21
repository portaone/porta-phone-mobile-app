import 'package:api/api.dart' as api;

import 'package:webtrit_phone/models/models.dart';

mixin AttachmentLinkApiMapper {
  AttachmentLink attachmentLinkFromApi(api.AttachmentLink link) {
    return AttachmentLink(url: link.url, thumbnailUrl: link.thumbnailUrl, expiresAt: link.expiresAt);
  }
}
