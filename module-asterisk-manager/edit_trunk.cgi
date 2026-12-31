#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Create or edit a PJSIP trunk

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'trunk_title'}, "", undef, 1, 1);
&acl_can('trunks') || &error($text{'eacl'});

my $id = $in{'id'};
my $d;
my $create = 1;
if ($id ne '') {
	$create = 0;
	$d = &get_trunk($id);
	}
else {
	$d = { 'id' => '', 'host' => '', 'context' => 'from-trunk',
	       'from_domain' => '', 'from_user' => '',
	       'codecs' => 'alaw', 'transport' => '',
	       'dtmf' => 'rfc4733', 'username' => '', 'password' => '',
	       'reguser' => '', 'regserver' => '', 'expiration' => 300,
	       'match' => '', 'static' => 0, 'sdp_owner' => '' };
	}
my $port = $d->{'section'} ?
	   &trunk_port($d) : '';
if ($in{'port'} ne '') {
	$port = $in{'port'};
	}

print &ui_form_start("save_trunk.cgi", "post");
print &ui_hidden("create", $create);
print &ui_hidden("oldid", $id);
print &ui_table_start($create ? $text{'trunk_create_title'} :
			       $text{'trunk_edit_title'});
if (!$create) {
	print &ui_table_row($text{'trunk_id'},
		"<b>".&html_escape($id)."</b>");
	print &ui_hidden("id", $id);
	}
else {
	print &ui_table_row($text{'trunk_id'},
		&ui_textbox("id", $d->{'id'}, 20));
	}
print &ui_table_row($text{'trunk_static'},
	&ui_yesno_radio("static", $d->{'static'} ? '1' : '0'));
print &ui_table_row($text{'trunk_host'},
	&ui_textbox("host", $d->{'host'}, 40));
print &ui_table_row($text{'trunk_port'},
	&ui_textbox("port", $port ne '' ? $port : 5060, 8));
print &ui_table_row($text{'trunk_context'},
	&ui_textbox("context", $d->{'context'} ne '' ? $d->{'context'} :
		     'from-trunk', 20));
print &ui_table_row($text{'trunk_codecs'},
	&ui_textbox("codecs", $d->{'codecs'}, 40));
print &ui_table_hr();
print &ui_table_span("<b>".$text{'trunk_advanced'}."</b>");
print &ui_table_row($text{'trunk_username'},
	&ui_textbox("username", $d->{'username'}, 30));
print &ui_table_row($text{'trunk_password'},
	&ui_password("password", $d->{'password'}, 30));
print &ui_table_row($text{'trunk_fromdomain'},
	&ui_textbox("from_domain", $d->{'from_domain'}, 30));
print &ui_table_row($text{'trunk_fromuser'},
	&ui_textbox("from_user", $d->{'from_user'}, 30));
print &ui_table_row($text{'trunk_reguser'},
	&ui_textbox("reguser", $d->{'reguser'}, 30));
print &ui_table_row($text{'trunk_regserver'},
	&ui_textbox("regserver", $d->{'regserver'}, 50));
print &ui_table_row($text{'trunk_regexp'},
	&ui_textbox("expiration", $d->{'expiration'}, 8));
print &ui_table_row($text{'trunk_match'},
	&ui_textbox("match", $d->{'match'}, 40));
print &ui_table_row("sdp_owner",
	&ui_textbox("sdp_owner", $d->{'sdp_owner'}, 30));
my @transports = map { [ $_, $_ ] } &list_transports();
print &ui_table_row($text{'trunk_transport'},
	&ui_select("transport", $d->{'transport'},
		   [ [ '', '-' ], @transports ]));
print &ui_table_row($text{'trunk_dtmf'},
	&ui_select("dtmf", $d->{'dtmf'},
		   [ [ 'rfc4733', 'rfc4733' ], [ 'inband', 'inband' ],
		     [ 'info', 'info' ], [ 'auto', 'auto' ],
		     [ 'none', 'none' ] ]));
print &ui_table_end();
print &ui_form_end([ [ undef, $text{'save'} ] ]);

if (!$create) {
	print &ui_form_start("delete_trunk.cgi", "post");
	print &ui_hidden("id", $id);
	print &ui_form_end([ [ 'deleting', $text{'trunk_delete'} ] ]);
	}

&ui_print_footer("list_trunks.cgi", $text{'trunk_return'});
