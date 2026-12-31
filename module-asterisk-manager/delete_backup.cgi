#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Delete a backup

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('backup') || &error($text{'eacl'});
&backup_delete($in{'file'});
&redirect("backup.cgi?deleted=".&urlize(($in{'file'} =~ /([^\/]+)$/)[0]));
