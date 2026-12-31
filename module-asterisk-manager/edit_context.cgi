#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Create or edit a dialplan context

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'dp_title'}, "", undef, 1, 1);
&acl_can('dialplan') || &error($text{'eacl'});

my $file = $in{'file'} ne '' ? $in{'file'} : $config{'extensions_file'};
my $name = $in{'name'};
my $create = 1;
my $text_block = "";

if ($name ne '') {
	$create = 0;
	my $block = &read_context_block($file, $name);
	&error(&text('ctx_enoexists', &html_escape($name))) if (!defined($block));
	$text_block = $block;
	}

print &ui_form_start("save_context.cgi", "post");
print &ui_hidden("create", $create);
print &ui_hidden("oldname", $name);
print &ui_hidden("file", $file);
print &ui_table_start($create ? $text{'ctx_create'} :
			       $text{'ctx_edit'});
if (!$create) {
	print &ui_table_row($text{'ctx_name'},
		"<b>".&html_escape($name)."</b>");
	print &ui_hidden("name", $name);
	}
else {
	print &ui_table_row($text{'ctx_name'},
		&ui_textbox("name", $name, 30));
	}
print &ui_table_row($text{'ctx_body'},
	&ui_textarea("block", $text_block, 100, 20));
print &ui_table_end();
print &ui_form_end([ [ undef, $text{'save'} ],
		     [ 'reload', $text{'dp_reload'} ] ]);

&ui_print_footer("dialplan.cgi", $text{'dp_return'});
