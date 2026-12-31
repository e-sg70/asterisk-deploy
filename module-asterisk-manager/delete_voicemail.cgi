#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Delete a voicemail box

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('voicemail') || &error($text{'eacl'});

my $context = $in{'context'} ne '' ? $in{'context'} : 'default';
my $mailbox = $in{'mailbox'};
&error(&text('vm_enoexists', &html_escape($mailbox)))
	if (!defined(&get_voicemail_box($context, $mailbox)));
&delete_voicemail_box($context, $mailbox);
&redirect("voicemail.cgi?context=".&urlize($context).
	  "&deleted=".&urlize($mailbox));
