import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common/widgets/moyoung_brand.dart';
import 'package:get/get.dart';

import '../../common.dart';

Widget getConnectionPageTitle(BuildContext context, bool isWeb) {
  return Row(
    children: [
      Expanded(
          child: Row(
        children: [
          AutoSizeText(
            '控制远程桌面',
            maxLines: 1,
            style: MoYoungBrand.titleStyle(context).copyWith(fontSize: 20),
          ).marginOnly(right: 6),
          Tooltip(
            waitDuration: Duration(milliseconds: 300),
            message: translate(isWeb ? "web_id_input_tip" : "id_input_tip"),
            child: Icon(
              Icons.help_outline_outlined,
              size: 16,
              color: MoYoungBrand.muted,
            ),
          ),
        ],
      )),
    ],
  );
}
