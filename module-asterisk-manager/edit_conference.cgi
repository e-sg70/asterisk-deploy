#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Create or edit a conference

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'conf_title'}, "", undef, 1, 1);
&acl_can('conferences') || &error($text{'eacl'});

my $name = $in{'name'};
my $d;
my $create = 1;
if ($name ne '') {
	$create = 0;
	$d = &get_conference($name);
	&error(&text('conf_enoexists', &html_escape($name))) if (!$d);
	}
else {
	$d = { 'name' => '', 'number' => '', 'max_members' => 20,
	       'record' => 0, 'announce' => 1, 'sample_rate' => '',
	       'pin' => '' };
	}

print &ui_form_start("save_conference.cgi", "post");
print &ui_hidden("create", $create);
print &ui_hidden("oldname", $name);
print &ui_table_start($create ? $text{'conf_create'} : $text{'conf_edit'});
if (!$create) {
	print &ui_table_row($text{'conf_name'},
		"<b>".&html_escape($name)."</b>");
	print &ui_hidden("name", $name);
	}
else {
	print &ui_table_row($text{'conf_name'},
		&ui_textbox("name", $d->{'name'}, 20).
		" &nbsp; ".$text{'conf_name_hint'});
	}
print &ui_table_row($text{'conf_number'},
	&ui_textbox("number", $d->{'number'}, 10).
	" &nbsp; ".$text{'conf_number_hint'});
print &ui_table_row($text{'conf_pin'},
	&ui_textbox("pin", $d->{'pin'} || '', 10).
	" &nbsp; ".$text{'conf_pin_hint'});
print &ui_table_row($text{'conf_max'},
	&ui_textbox("max_members", $d->{'max_members'}, 5));
print &ui_table_row($text{'conf_record'},
	&ui_yesno_radio("record", $d->{'record'} =~ /^yes$/i ||
				   $d->{'record'} eq '1' ? 1 : 0));
print &ui_table_row($text{'conf_announce'},
	&ui_yesno_radio("announce", $d->{'announce'} ? 1 : 0));
print &ui_table_row($text{'conf_rate'},
	&ui_select("sample_rate", $d->{'sample_rate'},
		[ [ '', 'auto' ], [ '8000', '8000 Hz' ],
		  [ '16000', '16000 Hz' ], [ '32000', '32000 Hz' ],
		  [ '48000', '48000 Hz' ] ]));
print &ui_table_end();
print &ui_form_end([ [ undef, $text{'save'} ] ]);

if (!$create) {
	print &ui_form_start("delete_conference.cgi", "post");
	print &ui_hidden("name", $name);
	print &ui_form_end([ [ 'confirm', $text{'conf_delete'} ] ]);
	}

&ui_print_footer("list_conferences.cgi", $text{'conf_return'});
