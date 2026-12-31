#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Create or edit a voicemail box

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'vm_title'}, "", undef, 1, 1);
&acl_can('voicemail') || &error($text{'eacl'});

my $context = $in{'context'} ne '' ? $in{'context'} : 'default';
my $mailbox = $in{'mailbox'};
my $d;
my $create = 1;
if ($mailbox ne '') {
	$create = 0;
	$d = &get_voicemail_box($context, $mailbox);
	&error(&text('vm_enoexists', &html_escape($mailbox))) if (!$d);
	}
else {
	$d = { 'mailbox' => '', 'pin' => '', 'name' => '', 'email' => '',
	       'options' => '' };
	}
my ($attach) = $d->{'options'} =~ /attach=(\w+)/;
my ($delete) = $d->{'options'} =~ /delete=(\w+)/;
my ($tz) = $d->{'options'} =~ /tz=(\S+)/;

print &ui_form_start("save_voicemail.cgi", "post");
print &ui_hidden("create", $create);
print &ui_hidden("context", $context);
print &ui_table_start($create ? $text{'vm_create'} : $text{'vm_edit'});
if (!$create) {
	print &ui_table_row($text{'vm_mailbox'},
		"<b>".&html_escape($mailbox)."</b>");
	print &ui_hidden("mailbox", $mailbox);
	}
else {
	print &ui_table_row($text{'vm_mailbox'},
		&ui_textbox("mailbox", $d->{'mailbox'}, 10));
	}
print &ui_table_row($text{'vm_pin'},
	&ui_textbox("pin", $d->{'pin'}, 10));
print &ui_table_row($text{'vm_name'},
	&ui_textbox("fullname", $d->{'name'}, 30));
print &ui_table_row($text{'vm_email'},
	&ui_textbox("email", $d->{'email'}, 40).
	" &nbsp; ".$text{'vm_email_hint'});
print &ui_table_row($text{'vm_attach'},
	&ui_yesno_radio("attach", $attach eq 'yes' ? 1 : 0));
print &ui_table_row($text{'vm_delete'},
	&ui_yesno_radio("delete", $delete eq 'yes' ? 1 : 0));
print &ui_table_end();
print &ui_form_end([ [ undef, $text{'save'} ] ]);

&ui_print_footer("voicemail.cgi?context=".&urlize($context),
		 $text{'vm_return'});
